-- Lobby Resync Fix - CLIENT side
-- When the host re-sends peer_handshake for a peer we already created, vanilla only
-- answers if that peer is ip_verified. A peer stuck before the exchange is not
-- verified yet, so vanilla ignores the retry and the pair never recovers.
-- Here we answer the retry in that case too. The host only re-sends the handshake
-- while it still has this client marked as 'asked', so this cannot confirm early.

dofile((ModPath or "mods/LobbyResyncFix/") .. "common.lua")
local Fix = PDLobbyFix
Fix.write("client.lua starting")

local orig_peer_handshake = ClientNetworkSession.peer_handshake

function ClientNetworkSession:peer_handshake(name, peer_id, ...)
	local existing = self._peers[peer_id]

	Fix.say("handshake received for peer %s (%s)", Fix.label(peer_id), existing and "already known" or "new")

	if existing and not existing:ip_verified() and self._server_peer then
		if existing:rpc() then
			Fix.say("retry for known peer %s, re-sending connection_established", Fix.label(peer_id))
			self._server_peer:send("connection_established", peer_id)
		else
			Fix.say("retry for known peer %s but it has no rpc yet", Fix.label(peer_id))
		end
	end

	return orig_peer_handshake(self, name, peer_id, ...)
end

-- Host asked us to start the direct exchange with this peer.
-- Counts requests per peer. The first is normal. A 2nd (or 4th, ...) means the
-- exchange did not complete, so the direct connection to that peer is suspect.
Fix.requests = Fix.requests or {}

function Fix.reconnect_peer(peer)
	local ok, err = pcall(function()
		local rpc = Network:handshake(peer:user_id(), nil, SystemInfo:matchmaking_protocol())
		Network:add_co_client(rpc)
		peer:set_rpc(rpc)
	end)

	Fix.say("reconnect to peer %s: %s", Fix.label(peer:id()), ok and "done" or ("FAILED " .. tostring(err)))
	return ok
end

local orig_requested_info = ClientNetworkSession.on_peer_requested_info

function ClientNetworkSession:on_peer_requested_info(peer_id)
	local peer = self._peers[peer_id]

	if not peer then
		Fix.say("host asked us to exchange info with peer %s, but we do NOT know that peer", Fix.label(peer_id))
		return orig_requested_info(self, peer_id)
	end

	local r = Fix.requests[peer_id]
	if not r or r.peer ~= peer then
		r = { peer = peer, n = 0 }
		Fix.requests[peer_id] = r
	end
	r.n = r.n + 1

	local rpc = peer:rpc()
	Fix.say("host asked us to exchange info with peer %s (request #%d, rpc=%s, ip=%s, ip_verified=%s)",
		Fix.label(peer_id), r.n, tostring(rpc ~= nil), tostring(peer:ip()), tostring(peer:ip_verified()))

	if Fix.reconnect and r.n >= 2 and r.n % 2 == 0 then
		Fix.reconnect_peer(peer)
	end

	return orig_requested_info(self, peer_id)
end

-- Host confirmed both sides are connected
Hooks:PostHook(ClientNetworkSession, "on_mutual_connection", "PDLobbyFix_ClientMutual", function(self, other_peer_id)
	Fix.requests[other_peer_id] = nil
	Fix.say("mutual connection confirmed with peer %s", Fix.label(other_peer_id))
end)

Fix.write("client.lua loaded")
