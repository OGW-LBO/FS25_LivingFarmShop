-- PlaceableFarmShop
-- Farm shop placeable: a drop-off point takes the farm's own goods into the shop storage,
-- the goods are sold from there during opening hours. Only the owning farm can deliver.
-- OGW

PlaceableFarmShop = {}

PlaceableFarmShop.SPEC_NAME = g_currentModName .. ".farmShop"
PlaceableFarmShop.SPEC_TABLE_NAME = "spec_" .. PlaceableFarmShop.SPEC_NAME
PlaceableFarmShop.XML_KEY = "placeable.farmShop"

function PlaceableFarmShop.prerequisitesPresent(specializations)
    return true
end

function PlaceableFarmShop.registerOverwrittenFunctions(placeableType)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "setOwnerFarmId", PlaceableFarmShop.setOwnerFarmId)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "collectPickObjects", PlaceableFarmShop.collectPickObjects)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "updateInfo", PlaceableFarmShop.updateInfo)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "getNeedHourChanged", PlaceableFarmShop.getNeedHourChanged)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "getNeedMinuteChanged", PlaceableFarmShop.getNeedMinuteChanged)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "getNeedDayChanged", PlaceableFarmShop.getNeedDayChanged)
end

function PlaceableFarmShop.registerEventListeners(placeableType)
    SpecializationUtil.registerEventListener(placeableType, "onLoad", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onDelete", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onFinalizePlacement", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onReadStream", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onWriteStream", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onReadUpdateStream", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onWriteUpdateStream", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onHourChanged", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onMinuteChanged", PlaceableFarmShop)
    SpecializationUtil.registerEventListener(placeableType, "onDayChanged", PlaceableFarmShop)
end

function PlaceableFarmShop.registerXMLPaths(schema, basePath)
    schema:setXMLSpecializationType("FarmShop")
    local key = basePath .. ".farmShop"
    schema:register(XMLValueType.FLOAT, key .. "#capacityPerFillType", "Storage capacity for each good", 4000)
    UnloadingStation.registerXMLPaths(schema, key .. ".unloadingStation")
    Storage.registerXMLPaths(schema, key .. ".storage")
    schema:register(XMLValueType.STRING, key .. ".display.item(?)#fillType", "Good shown by the item steps")
    schema:register(XMLValueType.NODE_INDEX, key .. ".display.item(?)#node", "Parent of the item steps, one child per step")
    schema:setXMLSpecializationType()
end

function PlaceableFarmShop.registerSavegameXMLPaths(schema, basePath)
    Storage.registerSavegameXMLPaths(schema, basePath .. ".storage")
    schema:register(XMLValueType.FLOAT, basePath .. "#soldLiters", "Liters sold today", 0)
    schema:register(XMLValueType.FLOAT, basePath .. "#soldMoney", "Takings of today", 0)
    schema:register(XMLValueType.INT, basePath .. "#soldDay", "Day the sales figures belong to")
end

-- Setup -------------------------------------------------------------------------------------

function PlaceableFarmShop:onLoad(savegame)
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    local xmlFile = self.xmlFile
    local key = PlaceableFarmShop.XML_KEY

    spec.unloadingStation = nil
    spec.storage = nil
    spec.isRegistered = false
    spec.dirtyFlag = self:getNextDirtyFlag()
    FarmShopSales.init(spec)
    FarmShopDelivery.init(spec)
    FarmShopDisplay.init(spec)
    FarmShopInfo.init(spec)

    FarmShopGoods.prepareCategory()

    local station = UnloadingStation.new(self.isServer, self.isClient)
    if not station:load(self.components, xmlFile, key .. ".unloadingStation", self.customEnvironment, self.i3dMappings, self.components[1].node) then
        station:delete()
        Logging.xmlError(xmlFile, "Failed to load the farm shop unloading station")
        self:setLoadingState(PlaceableLoadingState.ERROR)
        return
    end
    station.owningPlaceable = self
    station.hasStoragePerFarm = false
    PlaceableFarmShop.restrictToOwner(self, station)
    spec.unloadingStation = station

    local storage = Storage.new(self.isServer, self.isClient)
    if not storage:load(self.components, xmlFile, key .. ".storage", self.i3dMappings, self.baseDirectory) then
        storage:delete()
        Logging.xmlError(xmlFile, "Failed to load the farm shop storage")
        self:setLoadingState(PlaceableLoadingState.ERROR)
        return
    end
    local capacity = xmlFile:getValue(key .. "#capacityPerFillType", 4000)
    for fillTypeIndex in pairs(storage:getSupportedFillTypes()) do
        storage.capacities[fillTypeIndex] = capacity
    end
    spec.storage = storage

    FarmShopDisplay.load(self, spec, xmlFile, key)
end

function PlaceableFarmShop.restrictToOwner(shop, station)
    local addFillLevelFromTool = station.addFillLevelFromTool
    local getFreeCapacity = station.getFreeCapacity

    station.getIsFillAllowedFromFarm = function(_, farmId)
        return farmId == shop:getOwnerFarmId()
    end

    station.addFillLevelFromTool = function(target, farmId, ...)
        if farmId ~= shop:getOwnerFarmId() then
            return 0
        end
        return addFillLevelFromTool(target, farmId, ...)
    end

    if getFreeCapacity ~= nil then
        station.getFreeCapacity = function(target, fillTypeIndex, farmId, ...)
            if farmId ~= nil and farmId ~= shop:getOwnerFarmId() then
                return 0
            end
            return getFreeCapacity(target, fillTypeIndex, farmId, ...)
        end
    end
end

function PlaceableFarmShop:onFinalizePlacement()
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    if spec.unloadingStation == nil or spec.storage == nil then
        return
    end

    local storageSystem = g_currentMission.storageSystem
    local farmId = PlaceableFarmShop.getStorageFarmId(self:getOwnerFarmId())

    spec.unloadingStation:setOwnerFarmId(farmId, true)
    spec.unloadingStation:register(true)
    storageSystem:addUnloadingStation(spec.unloadingStation, self)

    spec.storage:setOwnerFarmId(farmId, true)
    spec.storage:register(true)
    storageSystem:addStorage(spec.storage)
    storageSystem:addStorageToUnloadingStation(spec.storage, spec.unloadingStation)

    spec.isRegistered = true
end

function PlaceableFarmShop:onDelete()
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    local storageSystem = g_currentMission.storageSystem

    FarmShopDisplay.delete(spec)
    FarmShopDelivery.cancel(self)

    if spec.unloadingStation ~= nil then
        if spec.isRegistered then
            storageSystem:removeStorageFromUnloadingStations(spec.storage, {spec.unloadingStation})
            storageSystem:removeUnloadingStation(spec.unloadingStation, self)
        end
        spec.unloadingStation:delete()
        spec.unloadingStation = nil
    end

    if spec.storage ~= nil then
        if spec.isRegistered then
            storageSystem:removeStorage(spec.storage)
        end
        spec.storage:delete()
        spec.storage = nil
    end

    spec.isRegistered = false
end

function PlaceableFarmShop.getStorageFarmId(farmId)
    if farmId == AccessHandler.EVERYONE then
        return AccessHandler.NOBODY
    end
    return farmId
end

-- Overwritten functions ---------------------------------------------------------------------

function PlaceableFarmShop:setOwnerFarmId(superFunc, farmId, noEventSend)
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    superFunc(self, farmId, noEventSend)
    FarmShopDelivery.cancel(self)

    local storageFarmId = PlaceableFarmShop.getStorageFarmId(farmId)
    if spec.storage ~= nil then
        spec.storage:setOwnerFarmId(storageFarmId, true)
    end
    if spec.unloadingStation ~= nil then
        spec.unloadingStation:setOwnerFarmId(storageFarmId, true)
    end
end

function PlaceableFarmShop:collectPickObjects(superFunc, node, target)
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    if spec.unloadingStation ~= nil then
        for _, unloadTrigger in ipairs(spec.unloadingStation.unloadTriggers) do
            if node == unloadTrigger.exactFillRootNode then
                return
            end
        end
    end

    superFunc(self, node, target)
end

function PlaceableFarmShop:updateInfo(superFunc, infoTable)
    superFunc(self, infoTable)
    FarmShopInfo.update(self, self[PlaceableFarmShop.SPEC_TABLE_NAME], infoTable)
end

function PlaceableFarmShop:getNeedHourChanged(superFunc)
    return true
end

function PlaceableFarmShop:getNeedMinuteChanged(superFunc)
    return self.isServer or superFunc(self)
end

function PlaceableFarmShop:getNeedDayChanged(superFunc)
    return true
end

-- Time --------------------------------------------------------------------------------------

function PlaceableFarmShop:onHourChanged()
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    FarmShopSales.onHourChanged(self, spec)
    FarmShopDelivery.onHourChanged(self, spec)
end

function PlaceableFarmShop:onMinuteChanged()
    FarmShopDelivery.onMinuteChanged(self, self[PlaceableFarmShop.SPEC_TABLE_NAME])
end

function PlaceableFarmShop:onDayChanged()
    FarmShopSales.onDayChanged(self, self[PlaceableFarmShop.SPEC_TABLE_NAME])
end

-- Savegame ----------------------------------------------------------------------------------

function PlaceableFarmShop:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    if spec.storage ~= nil then
        spec.storage:saveToXMLFile(xmlFile, key .. ".storage", usedModNames)
    end
    FarmShopSales.saveToXMLFile(spec, xmlFile, key)
end

function PlaceableFarmShop:loadFromXMLFile(xmlFile, key)
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
    if spec.storage ~= nil then
        spec.storage:loadFromXMLFile(xmlFile, key .. ".storage")
    end
    FarmShopSales.loadFromXMLFile(spec, xmlFile, key)
end

-- Network -----------------------------------------------------------------------------------

function PlaceableFarmShop:onWriteStream(streamId, connection)
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]

    NetworkUtil.writeNodeObjectId(streamId, NetworkUtil.getObjectId(spec.unloadingStation))
    spec.unloadingStation:writeStream(streamId, connection)
    g_server:registerObjectInStream(connection, spec.unloadingStation)

    NetworkUtil.writeNodeObjectId(streamId, NetworkUtil.getObjectId(spec.storage))
    spec.storage:writeStream(streamId, connection)
    g_server:registerObjectInStream(connection, spec.storage)

    FarmShopSales.writeStream(spec, streamId)
end

function PlaceableFarmShop:onReadStream(streamId, connection)
    local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]

    local stationId = NetworkUtil.readNodeObjectId(streamId)
    spec.unloadingStation:readStream(streamId, connection)
    g_client:finishRegisterObject(spec.unloadingStation, stationId)

    local storageId = NetworkUtil.readNodeObjectId(streamId)
    spec.storage:readStream(streamId, connection)
    g_client:finishRegisterObject(spec.storage, storageId)

    FarmShopSales.readStream(spec, streamId)
end

function PlaceableFarmShop:onWriteUpdateStream(streamId, connection, dirtyMask)
    if not connection:getIsServer() then
        local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
        if streamWriteBool(streamId, bitAND(dirtyMask, spec.dirtyFlag) ~= 0) then
            FarmShopSales.writeStream(spec, streamId)
        end
    end
end

function PlaceableFarmShop:onReadUpdateStream(streamId, timestamp, connection)
    if connection:getIsServer() then
        local spec = self[PlaceableFarmShop.SPEC_TABLE_NAME]
        if streamReadBool(streamId) then
            FarmShopSales.readStream(spec, streamId)
        end
    end
end
