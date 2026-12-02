-- Lobby Resync Fix - HOST side
-- The host tracks, for every client A and every other client B, a status in
-- A:handshakes()[B]:  "asked" -> "exchanging_info" -> true.
-- The game never retries if a step is lost, so the pair stays stuck forever.
-- This watches for statuses that stay stuck and re-sends the step that was lost.

dofile((ModPath or "mods/LobbyResyncFix/") .. "common.lua")
local Fix = PDLobbyFix
Fix.write("host.lua starting")

Fix.timeout       = 10   -- seconds a status may stay unchanged before we retry
Fix.max_tries     = 5    -- retries per stuck status before giving up
Fix.entries       = {}   -- ["a>b"] = { status, last, tries }
Fix.next_check    = 0
Fix.last_snapshot = ""

local function safe_send(peer, msg, ...)
	local ok, err = pcall(peer.send, peer, msg, ...)
	if not ok then
		Fix.say("send %s to peer %s failed: %s", tostring(msg), Fix.label(peer:id()), tostring(err))
	end
	return ok
end

-- a and b are NetworkPeer objects. status is a's status for b.
function Fix:recover(a, b, status, tries)
	local a_id, b_id = a:id(), b:id()
	local reverse = b:handshakes()[a_id]

	if status == "asked" then
		-- Peer a never confirmed it created peer b. Re-introduce b to a.
		-- Same call the game uses in HostStateBase:_introduce_old_peers_to_new_peer.
		self.say("RETRY %d: peer %s stuck on 'asked' for peer %s, re-sending handshake", tries, Fix.label(a_id), Fix.label(b_id))
		safe_send(a, "peer_handshake", b:connection_info())

	elseif status == "exchanging_info" then
		-- Both sides confirmed, but the direct P2P exchange never completed.
		if reverse == "exchanging_info" then
			if a_id < b_id then -- one entry handles the pair
				self.say("RETRY %d: peers %s and %s stuck exchanging info, re-sending exchange request", tries, Fix.label(a_id), Fix.label(b_id))
				safe_send(a, "peer_exchange_info", b_id)
				safe_send(b, "peer_exchange_info", a_id)
			end
		elseif reverse == true then
			self.say("RETRY %d: peer %s waiting on peer %s, re-sending exchange request", tries, Fix.label(a_id), Fix.label(b_id))
			safe_send(a, "peer_exchange_info", b_id)
			safe_send(b, "peer_exchange_info", a_id)
		end
		-- reverse == "asked" or nil: the other direction has its own entry and handles it
	end
end

function Fix:host_update(session)
	local t = TimerManager:wall():time()
	if t < self.next_check then
		return
	end
	self.next_check = t + 1

	local peers = session._peers
	local seen = {}
	local snapshot = {}
	local any_open = false

	for a_id, a in pairs(peers) do
		if a_id ~= 1 then
			for b_id, status in pairs(a:handshakes()) do
				local b = peers[b_id]

				if b and b_id ~= 1 then
					snapshot[#snapshot + 1] = Fix.label(a_id) .. " > " .. Fix.label(b_id) .. " = " .. tostring(status)
				end

				if b and b_id ~= 1 and (status == "asked" or status == "exchanging_info") then
					local key = a_id .. ">" .. b_id
					local e = self.entries[key]
					seen[key] = true
					any_open = true

					if not e or e.status ~= status then
						e = { status = status, last = t, tries = 0 }
						self.entries[key] = e
					end

					if a:loading() or b:loading() or not a:rpc() or not b:rpc() then
						-- Loading is slow and legitimate. Don't count it.
						e.last = t
					elseif e.tries < self.max_tries and t - e.last >= self.timeout then
						e.last = t
						e.tries = e.tries + 1
						self:recover(a, b, status, e.tries)

						if e.tries == self.max_tries then
							self.say("GIVING UP on %s > %s after %d tries (status %s)", Fix.label(a_id), Fix.label(b_id), e.tries, status)
						end
					end
				end
			end
		end
	end

	for key in pairs(self.entries) do
		if not seen[key] then
			self.entries[key] = nil
		end
	end

	-- Write the full status table to the file whenever it changes and something is unresolved
	table.sort(snapshot)
	local text = table.concat(snapshot, "   |   ")
	if any_open and text ~= self.last_snapshot then
		self.write("SNAPSHOT " .. text)
	end
	self.last_snapshot = text
end

Hooks:PostHook(HostNetworkSession, "update", "PDLobbyFix_HostUpdate", function(self)
	Fix:host_update(self)
end)

-- Timeline entry whenever a client reports a connection (file only)
Hooks:PostHook(HostNetworkSession, "on_peer_connection_established", "PDLobbyFix_HostConn", function(self, sender_peer, introduced_peer_id)
	Fix.write(string.format("peer %s reported connection to peer %s", Fix.label(sender_peer and sender_peer:id()), Fix.label(introduced_peer_id)))
end)

Fix.write("host.lua loaded")
