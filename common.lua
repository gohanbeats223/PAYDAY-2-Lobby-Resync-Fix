-- Lobby Resync Fix - shared helpers (loaded by every script with dofile)
-- Output goes to: the game log, the file lobbyfix_log.txt in this mod's folder,
-- and the in-game chat as a SYSTEM message.

PDLobbyFix = PDLobbyFix or {}
local Fix = PDLobbyFix

if Fix.common_loaded then
	return
end
Fix.common_loaded = true

if Fix.chat == nil then
	Fix.chat = true -- set to false to stop the SYSTEM chat messages
end

if Fix.reconnect == nil then
	-- EXPERIMENTAL: on the 2nd host request for a peer that is still not confirmed,
	-- re-create our direct connection to that peer. Set to false to only log.
	Fix.reconnect = true
end

Fix.dir = ModPath or "mods/LobbyResyncFix/"
Fix.file = Fix.dir .. "lobbyfix_log.txt"
Fix.header_written = false

local function role()
	local ok, r = pcall(function()
		if Network and managers and managers.network and managers.network:session() then
			return Network:is_server() and "HOST" or "CLIENT"
		end
		return "MENU"
	end)
	return ok and r or "?"
end

-- "3 [Name]" label for a peer id, using whatever this PC currently knows about
function Fix.label(id)
	local name
	pcall(function()
		local session = managers.network and managers.network:session()
		local peer = session and (session._peers[id]
			or (session._local_peer and session._local_peer:id() == id and session._local_peer)
			or (session._server_peer and session._server_peer:id() == id and session._server_peer))
		name = peer and peer:name()
	end)
	return tostring(id) .. (name and (" [" .. tostring(name) .. "]") or "")
end

-- File only (no chat, no game log)
function Fix.write(text)
	pcall(function()
		local f = io.open(Fix.file, "a")
		if not f then
			return
		end
		if not Fix.header_written then
			Fix.header_written = true
			f:write("\n===== game started " .. os.date("%Y-%m-%d %H:%M:%S") .. " =====\n")
		end
		f:write(os.date("%H:%M:%S") .. " [" .. role() .. "] " .. text .. "\n")
		f:close()
	end)
end

-- File + game log + SYSTEM chat
function Fix.say(fmt, ...)
	local ok, text = pcall(string.format, fmt, ...)
	if not ok then
		text = tostring(fmt)
	end

	Fix.write(text)
	log("[LobbyFix] " .. text)

	if Fix.chat and managers and managers.chat then
		pcall(function()
			managers.chat:_receive_message(ChatManager.GAME, "SYSTEM", "[LobbyFix] " .. text, tweak_data.system_chat_color)
		end)
	end
end

Fix.write("common.lua loaded, writing to " .. Fix.file)
