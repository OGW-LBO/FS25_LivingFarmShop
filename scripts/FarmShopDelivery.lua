-- FarmShopDelivery
-- Once per hour the shop fetches goods from the productions of its own farm. Only goods set to
-- distributing are taken, and only what is left after the game has supplied the productions.
-- Runs on the server, the storages send their new fill levels to the clients.
-- OGW

FarmShopDelivery = {}

-- Smaller amounts stay in the production until more has come together.
FarmShopDelivery.MIN_LITERS = 1

-- Storages of the shops that still wait for the delivery of this hour, keyed by shop.
FarmShopDelivery.waiting = {}

function FarmShopDelivery.init(spec)
    spec.deliveryRunning = false
    spec.deliveryStopped = false
end

function FarmShopDelivery.cancel(shop)
    FarmShopDelivery.waiting[shop] = nil
end

function FarmShopDelivery.getIsGameDistributing()
    local manager = g_currentMission.productionChainManager
    return manager.hourChangedDirty or manager.hourChangeUpdating
end

function FarmShopDelivery.getNumWaiting(farmId, fillTypeIndex)
    local numWaiting = 0
    for shop, storage in pairs(FarmShopDelivery.waiting) do
        if shop:getOwnerFarmId() == farmId and storage:getFreeCapacity(fillTypeIndex) >= FarmShopDelivery.MIN_LITERS then
            numWaiting = numWaiting + 1
        end
    end

    return numWaiting
end

function FarmShopDelivery.move(source, target, fillTypeIndex, liters)
    local oldLevel = target:getFillLevel(fillTypeIndex)
    target:setFillLevel(oldLevel + liters, fillTypeIndex)

    local moved = target:getFillLevel(fillTypeIndex) - oldLevel
    source:setFillLevel(source:getFillLevel(fillTypeIndex) - moved, fillTypeIndex)

    return moved
end

function FarmShopDelivery.fetchFrom(productionPoint, storage, farmId)
    local source = productionPoint.storage
    local liters = 0

    for fillTypeIndex, isDistributing in pairs(productionPoint.outputFillTypeIdsAutoDeliver) do
        if isDistributing then
            local numShops = FarmShopDelivery.getNumWaiting(farmId, fillTypeIndex) + 1
            local amount = math.min(source:getFillLevel(fillTypeIndex) / numShops, storage:getFreeCapacity(fillTypeIndex))
            if amount >= FarmShopDelivery.MIN_LITERS then
                liters = liters + FarmShopDelivery.move(source, storage, fillTypeIndex, amount)
            end
        end
    end

    return liters
end

function FarmShopDelivery.deliver(shop, spec)
    local farmId = shop:getOwnerFarmId()
    local price = ProductionPoint.DIRECT_DELIVERY_PRICE or 0
    local costs = 0

    FarmShopDelivery.waiting[shop] = nil
    spec.deliveryRunning = true
    for _, productionPoint in ipairs(g_currentMission.productionChainManager:getProductionPointsForFarmId(farmId)) do
        local liters = FarmShopDelivery.fetchFrom(productionPoint, spec.storage, farmId)
        if liters > 0 then
            costs = costs + liters * price * calcDistanceFrom(productionPoint.owningPlaceable.rootNode, shop.rootNode)
        end
    end
    spec.deliveryRunning = false

    if costs > 0 then
        g_currentMission:addMoney(-costs, farmId, MoneyType.PRODUCTION_COSTS or MoneyType.OTHER, true)
    end
end

function FarmShopDelivery.onHourChanged(shop, spec)
    if not shop.isServer or spec.storage == nil or spec.deliveryStopped then
        return
    end

    if spec.deliveryRunning then
        spec.deliveryRunning = false
        spec.deliveryStopped = true
        Logging.warning("FarmShop: deliveries to '%s' stopped after an error", shop:getName())
        return
    end

    if FarmShopDelivery.waiting[shop] ~= nil then
        FarmShopDelivery.deliver(shop, spec)
    end
    FarmShopDelivery.waiting[shop] = spec.storage
end

function FarmShopDelivery.onMinuteChanged(shop, spec)
    if FarmShopDelivery.waiting[shop] ~= nil and not FarmShopDelivery.getIsGameDistributing() then
        FarmShopDelivery.deliver(shop, spec)
    end
end
