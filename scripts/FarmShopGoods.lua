-- FarmShopGoods
-- Goods the farm shop takes and sells, their sales volume and the shop price.
-- Fill types are looked up by name, goods missing on the current map are left out.
-- OGW

FarmShopGoods = {}

FarmShopGoods.CATEGORY = "FARMSHOP_GOODS"
FarmShopGoods.PRICE_FACTOR = 1.4

FarmShopGoods.FRESH = 1
FarmShopGoods.PROCESSED = 2

FarmShopGoods.MONTHLY_LITERS = {
    [FarmShopGoods.FRESH] = 1500,
    [FarmShopGoods.PROCESSED] = 600
}

FarmShopGoods.LIST = {
    {"POTATO", FarmShopGoods.FRESH},
    {"CARROT", FarmShopGoods.FRESH},
    {"PARSNIP", FarmShopGoods.FRESH},
    {"BEETROOT", FarmShopGoods.FRESH},
    {"APPLE", FarmShopGoods.FRESH},
    {"CHERRY", FarmShopGoods.FRESH},
    {"PEAR", FarmShopGoods.FRESH},
    {"PLUM", FarmShopGoods.FRESH},
    {"QUINCE", FarmShopGoods.FRESH},
    {"GRAPE", FarmShopGoods.FRESH},
    {"STRAWBERRY", FarmShopGoods.FRESH},
    {"TOMATO", FarmShopGoods.FRESH},
    {"LETTUCE", FarmShopGoods.FRESH},
    {"SPRING_ONION", FarmShopGoods.FRESH},
    {"GARLIC", FarmShopGoods.FRESH},
    {"GREENBEAN", FarmShopGoods.FRESH},
    {"EGG", FarmShopGoods.PROCESSED},
    {"HONEY", FarmShopGoods.PROCESSED},
    {"SUGAR", FarmShopGoods.PROCESSED},
    {"MILK_BOTTLED", FarmShopGoods.PROCESSED},
    {"CHEESE", FarmShopGoods.PROCESSED},
    {"BUTTER", FarmShopGoods.PROCESSED},
    {"BREAD", FarmShopGoods.PROCESSED},
    {"CAKE", FarmShopGoods.PROCESSED},
    {"PRESERVEDCARROTS", FarmShopGoods.PROCESSED},
    {"PRESERVEDPARSNIP", FarmShopGoods.PROCESSED},
    {"PRESERVEDBEETROOT", FarmShopGoods.PROCESSED},
    {"JARRED_GREENBEAN", FarmShopGoods.PROCESSED},
    {"GRAPEJUICE", FarmShopGoods.PROCESSED},
    {"APPLEJUICE", FarmShopGoods.PROCESSED},
    {"CHERRYJUICE", FarmShopGoods.PROCESSED},
    {"PEARJUICE", FarmShopGoods.PROCESSED},
    {"PLUMJUICE", FarmShopGoods.PROCESSED},
    {"QUINCEJUICE", FarmShopGoods.PROCESSED},
    {"APPLEJAM", FarmShopGoods.PROCESSED},
    {"CHERRYJAM", FarmShopGoods.PROCESSED},
    {"PEARJAM", FarmShopGoods.PROCESSED},
    {"PLUMJAM", FarmShopGoods.PROCESSED},
    {"QUINCEJAM", FarmShopGoods.PROCESSED}
}

FarmShopGoods.classByFillType = {}
-- Goods that exist on the current map, in the order of the list.
FarmShopGoods.fillTypes = {}

function FarmShopGoods.prepareCategory()
    local categoryIndex = g_fillTypeManager:addFillTypeCategory(FarmShopGoods.CATEGORY, false)
    local classByFillType = {}
    local fillTypes = {}

    for _, good in ipairs(FarmShopGoods.LIST) do
        local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(good[1])
        if fillTypeIndex ~= nil then
            g_fillTypeManager:addFillTypeToCategory(fillTypeIndex, categoryIndex)
            classByFillType[fillTypeIndex] = good[2]
            table.insert(fillTypes, fillTypeIndex)
        end
    end

    FarmShopGoods.classByFillType = classByFillType
    FarmShopGoods.fillTypes = fillTypes
end

function FarmShopGoods.getMonthlyLiters(fillTypeIndex)
    local class = FarmShopGoods.classByFillType[fillTypeIndex] or FarmShopGoods.PROCESSED
    return FarmShopGoods.MONTHLY_LITERS[class]
end

function FarmShopGoods.getPricePerLiter(fillTypeIndex)
    local fillType = g_fillTypeManager:getFillTypeByIndex(fillTypeIndex)
    if fillType == nil then
        return 0
    end

    local period = g_currentMission.environment.currentPeriod
    local seasonal = fillType.economy.factors[period] or 1

    return fillType.pricePerLiter * seasonal * EconomyManager.getPriceMultiplier(fillTypeIndex) * FarmShopGoods.PRICE_FACTOR
end
