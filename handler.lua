-- Lobby Resync Fix - logs every incoming peer_exchange_info (direct messages from other guests too)

dofile((ModPath or "mods/LobbyResyncFix/") .. "common.lua")
local Fix = PDLobbyFix
Fix.write("handler.lua starting")

local ok, err = pcall(function()
	Hooks:PreHook(ConnectionNetworkHandler, "peer_exchange_info", "PDLobbyFix_ExchangeIn", function(self, peer_id, sender)
		local ok2, sender_peer = pcall(function()
			return self._verify_sender(sender)
		end)

		local sender_id = ok2 and sender_peer and sender_peer:id() or nil

		Fix.say("peer_exchange_info received: about peer %s, from %s", Fix.label(peer_id),
			sender_id and ("peer " .. Fix.label(sender_id)) or "UNKNOWN sender")
	end)
end)

if ok then
	Fix.write("handler.lua loaded")
else
	Fix.write("handler.lua FAILED to hook: " .. tostring(err))
end
