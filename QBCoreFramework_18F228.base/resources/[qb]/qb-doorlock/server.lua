local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })

-- Functions

local function showWarning(msg)
	print(('^3%s: %s^0'):format(Lang:t('general.warning'), msg))
end

local function removeItem(Player, item)
	if Config.Consumables[item.name] then
		Player.RemoveItem(item.name, item.amount >= Config.Consumables[item.name] and Config.Consumables[item.name] or 1)
	end
end

local function checkAndRemoveItem(Player, item, shouldRemove)
	if not item then return false end
	if shouldRemove then
		removeItem(Player, item)
	end
	return true
end

local function checkItems(Player, items, needsAll, shouldRemove)
	if needsAll == nil then needsAll = true end
	local isTable = type(items) == 'table'
	local isArray = isTable and table.type(items) == 'array' or false
	local totalItems = 0
	local count = 0
	if isTable then for _ in pairs(items) do totalItems += 1 end else totalItems = #items end
	local kvIndex
	if isArray then kvIndex = 2 else kvIndex = 1 end
	if isTable then
		for k, v in pairs(items) do
			local itemKV = { k, v }
			local item = Player.GetItemByName(itemKV[kvIndex])
			if needsAll then
				if checkAndRemoveItem(Player, item, false) then
					count += 1
				end
			else
				if checkAndRemoveItem(Player, item, shouldRemove) then
					return true
				end
			end
		end
		if count == totalItems then
			for k, v in pairs(items) do
				local itemKV = { k, v }
				local item = Player.GetItemByName(itemKV[kvIndex])
				checkAndRemoveItem(Player, item, shouldRemove)
			end
			return true
		end
	else -- Single item as string
		local item = Player.GetItemByName(items)
		return checkAndRemoveItem(Player, item, shouldRemove)
	end
	return false
end

local function isAuthorized(Player, door, usedLockpick)
	if door.allAuthorized then return true end

	if Config.AdminAccess and QBCore.Functions.HasPermission(Player.PlayerData.source, Config.AdminPermission) then
		if Config.Warnings then
			showWarning(Lang:t('general.warn_admin_privilege_used', { player = Player.PlayerData.name, license = Player.PlayerData.license }))
		end
		return true
	end

	if (door.pickable or door.lockpick) and usedLockpick then return true end

	if door.authorizedJobs then
		if door.authorizedJobs[Player.PlayerData.job.name] and Player.PlayerData.job.grade.level >= door.authorizedJobs[Player.PlayerData.job.name] then
			return true
		elseif type(door.authorizedJobs[1]) == 'string' then
			for _, job in pairs(door.authorizedJobs) do -- Support for old format
				if job == Player.PlayerData.job.name then return true end
			end
		end
	end

	if door.authorizedGangs then
		if door.authorizedGangs[Player.PlayerData.gang.name] and Player.PlayerData.gang.grade.level >= door.authorizedGangs[Player.PlayerData.gang.name] then
			return true
		elseif type(door.authorizedGangs[1]) == 'string' then
			for _, gang in pairs(door.authorizedGangs) do -- Support for old format
				if gang == Player.PlayerData.gang.name then return true end
			end
		end
	end

	if door.authorizedCitizenIDs then
		if door.authorizedCitizenIDs[Player.PlayerData.citizenid] then
			return true
		elseif type(door.authorizedCitizenIDs[1]) == 'string' then
			for _, id in pairs(door.authorizedCitizenIDs) do -- Support for old format
				if id == Player.PlayerData.citizenid then return true end
			end
		end
	end

	if door.items then return checkItems(Player, door.items, door.needsAllItems, true) end

	return false
end

local function SaveDoorStates()
	SaveResourceFile(GetCurrentResourceName(), './saves/doorstates.json', json.encode(Config.DoorStates), -1)
end

local function LoadDoorStates()
	local DoorStates = LoadResourceFile(GetCurrentResourceName(), './saves/doorstates.json')
	if DoorStates then
		DoorStates = json.decode(DoorStates)
		if not next(DoorStates) then return end

		for key, isLocked in pairs(DoorStates) do
			if Config.DoorList[key] ~= nil then
				Config.DoorList[key].locked = isLocked
			end
		end
		Config.DoorStates = DoorStates
	end
end

-- Callbacks

QBCore.Functions.CreateCallback('qb-doorlock:server:setupDoors', function(_, cb)
	cb(Config.DoorList)
end)

QBCore.Functions.CreateCallback('qb-doorlock:server:checkItems', function(source, cb, items, needsAll)
	local Player = exports['qb-core']:GetPlayer(source)
	cb(checkItems(Player, items, needsAll, false))
end)

-- Events

RegisterNetEvent('qb-doorlock:server:updateState', function(doorID, locked, src, usedLockpick, unlockAnyway, enableSounds, enableAnimation, sentSource)
	local playerId = sentSource or source
	local Player = exports['qb-core']:GetPlayer(playerId)
	if not Player then return end
	if type(doorID) ~= 'number' and type(doorID) ~= 'string' then
		if Config.Warnings then
			showWarning((Lang:t('general.warn_wrong_doorid_type', { player = Player.PlayerData.name, license = Player.PlayerData.license, doorID = doorID })))
		end
		return
	end

	if type(locked) ~= 'boolean' then
		if Config.Warnings then
			showWarning((Lang:t('general.warn_wrong_state', { player = Player.PlayerData.name, license = Player.PlayerData.license, state = locked })))
		end
		return
	end

	if not Config.DoorList[doorID] then
		if Config.Warnings then
			showWarning(Lang:t('general.warn_wrong_doorid', { player = Player.PlayerData.name, license = Player.PlayerData.license, doorID = doorID }))
		end
		return
	end

	if not unlockAnyway and not isAuthorized(Player, Config.DoorList[doorID], usedLockpick) then
		if Config.Warnings then
			showWarning(Lang:t('general.warn_no_authorisation', { player = Player.PlayerData.name, license = Player.PlayerData.license, doorID = doorID }))
		end
		return
	end

	Config.DoorList[doorID].locked = locked
	if Config.DoorStates[doorID] == nil then Config.DoorStates[doorID] = locked elseif Config.DoorStates[doorID] ~= locked then Config.DoorStates[doorID] = nil end
	TriggerClientEvent('qb-doorlock:client:setState', -1, playerId, doorID, locked, src or false, enableSounds, enableAnimation)

	if not Config.DoorList[doorID].autoLock then return end
	SetTimeout(Config.DoorList[doorID].autoLock, function()
		if Config.DoorList[doorID].locked then return end
		Config.DoorList[doorID].locked = true
		if Config.DoorStates[doorID] == nil then Config.DoorStates[doorID] = locked elseif Config.DoorStates[doorID] ~= locked then Config.DoorStates[doorID] = nil end
		TriggerClientEvent('qb-doorlock:client:setState', -1, playerId, doorID, true, src or false, enableSounds, enableAnimation)
	end)
end)

RegisterNetEvent('qb-doorlock:server:saveNewDoor', function(data, doubleDoor)
	local src = source
	if not QBCore.Functions.HasPermission(src, Config.CommandPermission) and not IsPlayerAceAllowed(src, 'command') then
		if Config.Warnings then
			showWarning(Lang:t('general.warn_no_permission_newdoor', { player = GetPlayerName(src), license = QBCore.Functions.GetIdentifier(src, 'license'), source = src }))
		end
		return
	end
	local Player = exports['qb-core']:GetPlayer(src)
	if not Player then return end
	local configData = {}
	local jobs, jobGrade, gangs, gangGrade, cids, items, doorType, identifier
	if data.job then
		jobGrade = tonumber(data.jobGrade) or 0
		configData.authorizedJobs = { [data.job] = jobGrade }
		jobs = "['" .. data.job .. "'] = " .. jobGrade
	end
	if data.gang then
		gangGrade = tonumber(data.gangGrade) or 0
		configData.authorizedGangs = { [data.gang] = gangGrade }
		gangs = "['" .. data.gang .. "'] = " .. gangGrade
	end
	if data.cid then
		configData.authorizedCitizenIDs = { [data.cid] = true }
		cids = "['" .. data.cid .. "'] = true"
	end
	if data.item then
		configData.items = { [data.item] = 1 }
		items = "['" .. data.item .. "'] = 1"
	end
	configData.locked = data.locked
	configData.pickable = data.pickable
	configData.cantUnlock = data.cantunlock
	configData.hideLabel = data.hidelabel
	configData.distance = data.distance
	configData.doorType = data.doortype
	configData.doorRate = 1.0
	configData.doorLabel = data.doorlabel
	doorType = "'" .. data.doortype .. "'"
	identifier = data.configfile .. '-' .. data.dooridentifier
	if doubleDoor then
		configData.doors = {
			{ objName = data.model[1], objYaw = data.heading[1], objCoords = data.coords[1] },
			{ objName = data.model[2], objYaw = data.heading[2], objCoords = data.coords[2] }
		}
	else
		configData.objName = data.model
		configData.objYaw = data.heading
		configData.objCoords = data.coords
		configData.fixText = false
	end

	local path = GetResourcePath(GetCurrentResourceName())

	if data.configfile then
		local tempfile, err = io.open(path:gsub('//', '/') .. '/configs/' .. string.gsub(data.configfile, '.lua', '') .. '.lua', 'a+')
		if tempfile then
			tempfile:close()
			path = path:gsub('//', '/') .. '/configs/' .. string.gsub(data.configfile, '.lua', '') .. '.lua'
		else
			return error(err)
		end
	else
		path = path:gsub('//', '/') .. '/config.lua'
	end

	local file = io.open(path, 'a+')
	local label = '\n\n-- ' .. data.dooridentifier .. ' ' .. Lang:t('general.created_by') .. ' ' .. Player.PlayerData.name .. "\nConfig.DoorList['" .. identifier .. "'] = {"
	file:write(label)
	for k, v in pairs(configData) do
		if k == 'authorizedJobs' or k == 'authorizedGangs' or k == 'authorizedCitizenIDs' or k == 'items' then
			local auth = jobs
			if k == 'authorizedGangs' then
				auth = gangs
			elseif k == 'authorizedCitizenIDs' then
				auth = cids
			elseif k == 'items' then
				auth = items
			end
			local str = ('\n    %s = { %s },'):format(k, auth)
			file:write(str)
		elseif k == 'doors' then
			local doors = {}
			for i = 1, 2 do
				doors[i] = ('    {objName = %s, objYaw = %s, objCoords = %s}'):format(configData.doors[i].objName, configData.doors[i].objYaw, configData.doors[i].objCoords)
			end
			local str = ('\n    %s = {\n    %s,\n    %s\n    },'):format(k, doors[1], doors[2])
			file:write(str)
		elseif k == 'doorType' then
			local str = ('\n    %s = %s,'):format(k, doorType)
			file:write(str)
		elseif k == 'doorLabel' then
			local str = ("\n    %s = '%s',"):format(k, v)
			file:write(str)
		else
			local str = ('\n    %s = %s,'):format(k, v)
			file:write(str)
		end
	end
	file:write('\n}')
	file:close()

	Config.DoorList[identifier] = configData
	TriggerClientEvent('qb-doorlock:client:newDoorAdded', -1, configData, identifier, src)
end)

AddEventHandler('onResourceStart', function(resource)
	if GetCurrentResourceName() == resource and Config.PersistentDoorStates then
		CreateThread(function()
			LoadDoorStates()
			Wait(1000)
			while true do
				Wait(Config.PersistentSaveInternal)
				SaveDoorStates()
			end
		end)
	end
end)

AddEventHandler('onResourceStop', function(resource)
	if GetCurrentResourceName() == resource and Config.PersistentDoorStates then
		SaveDoorStates()
	end
end)

RegisterNetEvent('txAdmin:events:scheduledRestart', function(eventData)
	if eventData.secondsRemaining == 60 then
		CreateThread(function()
			Wait(45000)
			SaveDoorStates()
		end)
	else
		SaveDoorStates()
	end
end)

RegisterNetEvent('qb-doorlock:server:removeLockpick', function(type)
	local Player = exports['qb-core']:GetPlayer(source)

	if not Player then return end

	if type == 'advancedlockpick' or type == 'lockpick' then
		Player.RemoveItem(type, 1)
	end
end)

-- Commands

QBCore.Commands.Add('newdoor', Lang:t('general.newdoor_command_description'), {}, false, function(source)
	TriggerClientEvent('qb-doorlock:client:addNewDoor', source)
end, Config.CommandPermission)

-- 선누도: 문 등록 지우기  /deldoor (가까운 문 이름 보기)  ·  /deldoor 이름 (지우기)
--   /newdoor 로 configs/파일.lua 에 만든 문만 지워요 (config.lua 원본 문은 안 건드려요)
local function doorPos(d)
	local c = d.objCoords or (d.doors and d.doors[1] and d.doors[1].objCoords)
	return c and vector3(c.x, c.y, c.z) or nil
end

local function findDoorId(name)
	if Config.DoorList[name] then return name end
	if tonumber(name) and Config.DoorList[tonumber(name)] then return tonumber(name) end
	for id in pairs(Config.DoorList) do
		-- 원본 config.lua 문은 번호(숫자) 키라서 건너뛰어요
		if type(id) == 'string' and id:sub(-(#name + 1)) == '-' .. name then return id end
	end
end

local function deleteDoor(src, name)
	local id = findDoorId(tostring(name))
	if not id then return TriggerClientEvent('QBCore:Notify', src, '그 이름의 문이 없어요. (/deldoor 로 가까운 문 이름 보기)', 'error') end
	local file = type(id) == 'string' and id:match('^(.-)%-') or nil
	if not file or file == '' then return TriggerClientEvent('QBCore:Notify', src, '원본 config.lua 의 문은 여기서 못 지워요.', 'error') end

	local path = 'configs/' .. file .. '.lua'
	local text = LoadResourceFile(GetCurrentResourceName(), path)
	if not text then return TriggerClientEvent('QBCore:Notify', src, ('설정 파일 %s 를 못 찾았어요.'):format(path), 'error') end
	local head = "Config.DoorList['" .. id .. "'] = {"
	local s = text:find(head, 1, true)
	if not s then return TriggerClientEvent('QBCore:Notify', src, '설정 파일에서 그 문을 못 찾았어요.', 'error') end
	-- 바로 위 '-- 이름 created by …' 주석 줄부터 지워요
	local before = text:sub(1, s - 1)
	local cstart = before:match('.*()\n\n%-%-') or s
	local e = text:find('\n}', s, true)
	if not e then return TriggerClientEvent('QBCore:Notify', src, '설정 파일 모양이 달라서 못 지웠어요.', 'error') end
	text = text:sub(1, cstart - 1) .. text:sub(e + 2)
	SaveResourceFile(GetCurrentResourceName(), path, text, -1)

	Config.DoorList[id] = nil
	if Config.DoorStates and Config.DoorStates[id] ~= nil then Config.DoorStates[id] = nil SaveDoorStates() end
	TriggerClientEvent('qb-doorlock:client:removeDoor', -1, id)
	TriggerClientEvent('QBCore:Notify', src, ('문 %s 를 지웠어요.'):format(id), 'success')
end

-- 선누도: 설정 파일 하나의 문 전부 지우기 (god)  예: sunnudo_houses
RegisterNetEvent('qb-doorlock:server:deleteDoorsInFile', function(file)
	local src = source
	if not QBCore.Functions.HasPermission(src, Config.CommandPermission) and not IsPlayerAceAllowed(src, 'command') then return end
	file = tostring(file or '')
	if not file:match('^[%w_]+$') then return end
	local ids = {}
	for id in pairs(Config.DoorList) do
		if type(id) == 'string' and id:sub(1, #file + 1) == file .. '-' then ids[#ids + 1] = id end
	end
	for _, id in ipairs(ids) do
		Config.DoorList[id] = nil
		if Config.DoorStates and Config.DoorStates[id] ~= nil then Config.DoorStates[id] = nil end
		TriggerClientEvent('qb-doorlock:client:removeDoor', -1, id)
	end
	SaveDoorStates()
	-- 파일은 비워 둬요 (파일이 없으면 /newdoor 가 다시 만들어요)
	SaveResourceFile(GetCurrentResourceName(), 'configs/' .. file .. '.lua', '', -1)
	print(('[qb-doorlock] %s 가 %s 의 문 %d개를 모두 지웠어요.'):format(GetPlayerName(src) or src, file, #ids))
	TriggerClientEvent('QBCore:Notify', src, ('%s 의 문 %d개를 모두 지웠어요.'):format(file, #ids), 'success', 7000)
end)

-- 선누도: bnd_property 문 세팅 메뉴에서 지우기 (god)
RegisterNetEvent('qb-doorlock:server:deleteDoor', function(name)
	local src = source
	if not QBCore.Functions.HasPermission(src, Config.CommandPermission) and not IsPlayerAceAllowed(src, 'command') then return end
	deleteDoor(src, name)
end)

QBCore.Commands.Add('deldoor', '문 등록 지우기 (이름 없이 쓰면 가까운 문 이름 보기)', { { name = '이름', help = '예: franklin_front 또는 sunnudo_houses-franklin_front' } }, false, function(source, args)
	local src = source
	local ped = GetPlayerPed(src)
	local pos = GetEntityCoords(ped)
	if not args[1] then
		local best, bestD
		for id, d in pairs(Config.DoorList) do
			local c = doorPos(d)
			if c then
				local dist = #(pos - c)
				if dist < 5.0 and (not bestD or dist < bestD) then best, bestD = id, dist end
			end
		end
		if not best then return TriggerClientEvent('QBCore:Notify', src, '5m 안에 등록된 문이 없어요.', 'error') end
		return TriggerClientEvent('QBCore:Notify', src, ('가까운 문: %s (%.1fm) → /deldoor %s 로 지워요'):format(best, bestD, best), 'primary', 12000)
	end

	deleteDoor(src, args[1])
end, Config.CommandPermission)

QBCore.Commands.Add('doordebug', Lang:t('general.doordebug_command_description'), {}, false, function(source)
	TriggerClientEvent('qb-doorlock:client:ToggleDoorDebug', source)
end, Config.CommandPermission)

-- 선누도: 다른 모드(bnd_property)가 문 열쇠 · 잠금을 바꿔요
--   SetDoorAuth(문ID, { [citizenid] = true, ... })  열쇠 가진 사람 (집주인 + 허용 목록)
--   SetDoorLocked(문ID, true|false)                  잠그기 · 열기 (모두에게 바로)
--   IsDoorLocked(문ID) / DoorExists(문ID)
local function sameAuth(a, b)
	a, b = a or {}, b or {}
	for k in pairs(a) do if not b[k] then return false end end
	for k in pairs(b) do if not a[k] then return false end end
	return true
end
exports('DoorExists', function(id) return Config.DoorList[id] ~= nil end)
exports('DoorPos', function(id) local d = Config.DoorList[id] return d and (d.objCoords or d.doors and d.doors[1] and d.doors[1].objCoords) or nil end)   -- 습격 (bnd_raid)
exports('IsDoorLocked', function(id) local d = Config.DoorList[id] return d and d.locked == true end)
exports('SetDoorAuth', function(id, cids)
	local d = Config.DoorList[id]
	if not d then return false end
	if d.cantUnlock == nil and sameAuth(d.authorizedCitizenIDs, cids) then return true end
	d.authorizedCitizenIDs = cids or {}
	d.cantUnlock = nil
	TriggerClientEvent('qb-doorlock:client:doorAuth', -1, id, d.authorizedCitizenIDs)
	return true
end)
exports('SetDoorLocked', function(id, locked)
	local d = Config.DoorList[id]
	if not d then return false end
	locked = locked == true
	if d.locked == locked then return true end
	d.locked = locked
	if Config.DoorStates[id] == nil then Config.DoorStates[id] = locked elseif Config.DoorStates[id] ~= locked then Config.DoorStates[id] = nil end
	SaveDoorStates()
	TriggerClientEvent('qb-doorlock:client:setState', -1, 0, id, locked, false, true, false)
	return true
end)
