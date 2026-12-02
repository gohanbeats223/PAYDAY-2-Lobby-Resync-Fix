-- Lobby Resync Fix - shows every handshake status change (host only)

dofile((ModPath or "mods/LobbyResyncFix/") .. "common.lua")
local Fix = PDLobbyFix
Fix.write("debug.lua starting")

Hooks:PostHook(NetworkPeer, "set_handshake_status", "PDLobbyFix_StatusDebug", function(self, introduced_peer_id, status)
	local ok, is_host = pcall(function()
		return managers.network and managers.network:session() and Network:is_server()
	end)

	if ok and is_host then
		Fix.say("peer %s -> peer %s: %s", Fix.label(self:id()), Fix.label(introduced_peer_id), tostring(status))
	end
end)

Fix.write("debug.lua loaded")
