-- FarmShopSales
-- Sells goods out of the shop storage once per hour while the shop is open. Only the server
-- decides what is sold, the takings of the day are sent to the clients for the info box.
-- OGW

FarmShopSales = {}

FarmShopSales.OPEN_HOUR = 8
FarmShopSales.CLOSE_HOUR = 19

-- Weight of each sales hour, keyed by the hour that has just begun. The weights add up to 11,
-- one per opening hour, so a full month sells the monthly volume on average.
FarmShopSales.HOUR_WEIGHTS = {
    [9] = 0.6, [10] = 0.8, [11] = 1.0, [12] = 1.2, [13] = 1.1, [14] = 0.9,
    [15] = 0.9, [16] = 1.0, [17] = 1.2, [18] = 1.3, [19] = 1.0
}
FarmShopSales.OPENING_HOURS = 11

FarmShopSales.SEASON_FACTORS = {1.0, 1.15, 1.1, 0.8}
FarmShopSales.RAIN_FACTOR = 0.6
FarmShopSales.RANDOM_MIN = 0.3
FarmShopSales.RANDOM_RANGE = 1.4

-- Up to this number of goods each one sells at its full volume, beyond it they share the customers.
FarmShopSales.FULL_DEMAND_GOODS = 6
-- Less than this is sold off completely with the next sale.
FarmShopSales.REMAINDER_LITERS = 25

function FarmShopSales.init(spec)
    spec.soldLiters = 0
    spec.soldMoney = 0
    spec.soldDay = FarmShopSales.getDay()
    spec.salesRunning = false
    spec.salesStopped = false
end

function FarmShopSales.getDay()
    return g_currentMission.environment.currentMonotonicDay
end

function FarmShopSales.getSoldToday(spec)
    if spec.soldDay ~= FarmShopSales.getDay() then
        return 0, 0
    end
    return spec.soldLiters, spec.soldMoney
end

function FarmShopSales.resetOnNewDay(shop, spec)
    local day = FarmShopSales.getDay()
    if spec.soldDay ~= day then
        spec.soldLiters = 0
        spec.soldMoney = 0
        spec.soldDay = day
        shop:raiseDirtyFlags(spec.dirtyFlag)
    end
end

function FarmShopSales.getIsOpen()
    local hour = g_currentMission.environment.currentHour
    return hour >= FarmShopSales.OPEN_HOUR and hour < FarmShopSales.CLOSE_HOUR
end

function FarmShopSales.getDemandFactor()
    local environment = g_currentMission.environment
    local season = math.floor((environment.currentPeriod - 1) / 3) + 1
    local factor = FarmShopSales.SEASON_FACTORS[season] or 1

    if environment.weather:getIsRaining() then
        factor = factor * FarmShopSales.RAIN_FACTOR
    end

    return factor / (FarmShopSales.OPENING_HOURS * math.max(environment.daysPerPeriod, 1))
end

function FarmShopSales.getShareFactor(storage)
    local numGoods = 0
    for _, fillLevel in pairs(storage:getFillLevels()) do
        if fillLevel > 0 then
            numGoods = numGoods + 1
        end
    end

    return math.sqrt(FarmShopSales.FULL_DEMAND_GOODS / math.max(numGoods, FarmShopSales.FULL_DEMAND_GOODS))
end

function FarmShopSales.sellHour(storage, weight)
    local factor = weight * FarmShopSales.getDemandFactor() * FarmShopSales.getShareFactor(storage)
    local liters = 0
    local money = 0

    for fillTypeIndex, fillLevel in pairs(storage:getFillLevels()) do
        if fillLevel > 0 then
            local random = FarmShopSales.RANDOM_MIN + math.random() * FarmShopSales.RANDOM_RANGE
            local sold = math.min(fillLevel, FarmShopGoods.getMonthlyLiters(fillTypeIndex) * factor * random)
            if fillLevel - sold < FarmShopSales.REMAINDER_LITERS then
                sold = fillLevel
            end

            storage:setFillLevel(fillLevel - sold, fillTypeIndex)
            liters = liters + sold
            money = money + sold * FarmShopGoods.getPricePerLiter(fillTypeIndex)
        end
    end

    return liters, money
end

function FarmShopSales.onHourChanged(shop, spec)
    if not shop.isServer or spec.storage == nil or spec.salesStopped then
        return
    end

    if spec.salesRunning then
        spec.salesRunning = false
        spec.salesStopped = true
        Logging.warning("FarmShop: sales of '%s' stopped after an error", shop:getName())
        return
    end

    local weight = FarmShopSales.HOUR_WEIGHTS[g_currentMission.environment.currentHour]
    local farmId = shop:getOwnerFarmId()
    if weight == nil or farmId == FarmlandManager.NO_OWNER_FARM_ID then
        return
    end

    spec.salesRunning = true
    FarmShopSales.resetOnNewDay(shop, spec)
    local liters, money = FarmShopSales.sellHour(spec.storage, weight)
    spec.salesRunning = false

    if liters > 0 then
        g_currentMission:addMoney(money, farmId, MoneyType.SOLD_PRODUCTS, true)
        spec.soldLiters = spec.soldLiters + liters
        spec.soldMoney = spec.soldMoney + money
        shop:raiseDirtyFlags(spec.dirtyFlag)
    end
end

function FarmShopSales.onDayChanged(shop, spec)
    if shop.isServer then
        FarmShopSales.resetOnNewDay(shop, spec)
    end
end

function FarmShopSales.writeStream(spec, streamId)
    streamWriteFloat32(streamId, spec.soldLiters)
    streamWriteFloat32(streamId, spec.soldMoney)
    streamWriteInt32(streamId, spec.soldDay)
end

function FarmShopSales.readStream(spec, streamId)
    spec.soldLiters = streamReadFloat32(streamId)
    spec.soldMoney = streamReadFloat32(streamId)
    spec.soldDay = streamReadInt32(streamId)
end

function FarmShopSales.saveToXMLFile(spec, xmlFile, key)
    xmlFile:setValue(key .. "#soldLiters", spec.soldLiters)
    xmlFile:setValue(key .. "#soldMoney", spec.soldMoney)
    xmlFile:setValue(key .. "#soldDay", spec.soldDay)
end

function FarmShopSales.loadFromXMLFile(spec, xmlFile, key)
    spec.soldLiters = xmlFile:getValue(key .. "#soldLiters", 0)
    spec.soldMoney = xmlFile:getValue(key .. "#soldMoney", 0)
    spec.soldDay = xmlFile:getValue(key .. "#soldDay", spec.soldDay)
end
