-- FarmShopInfo
-- Info box at the counter: opening hours, the takings of the day and all goods in stock with
-- the current shop price, always in the order of the goods list.
-- OGW

FarmShopInfo = {}

FarmShopInfo.MAX_GOODS = 30
-- The game asks for the box every frame, the lines are rebuilt after this many milliseconds.
FarmShopInfo.REFRESH_TIME = 500

function FarmShopInfo.init(spec)
    spec.infoLines = {}
    spec.infoNextRefresh = 0
    spec.infoRunning = false
    spec.infoStopped = false
end

function FarmShopInfo.update(shop, spec, infoTable)
    if spec.storage == nil or spec.infoStopped then
        return
    end

    if spec.infoRunning then
        spec.infoRunning = false
        spec.infoStopped = true
        Logging.warning("FarmShop: info box of '%s' stopped after an error", shop:getName())
        return
    end

    if g_time >= spec.infoNextRefresh then
        spec.infoNextRefresh = g_time + FarmShopInfo.REFRESH_TIME
        spec.infoRunning = true
        table.clear(spec.infoLines)
        FarmShopInfo.addSales(spec, spec.infoLines)
        FarmShopInfo.addGoods(spec, spec.infoLines)
        spec.infoRunning = false
    end

    for _, line in ipairs(spec.infoLines) do
        table.insert(infoTable, line)
    end
end

function FarmShopInfo.addSales(spec, lines)
    local hoursKey = FarmShopSales.getIsOpen() and "farmShop_info_open" or "farmShop_info_closed"
    table.insert(lines, {
        title = g_i18n:getText("farmShop_info_hours"),
        text = string.format(g_i18n:getText(hoursKey), FarmShopSales.OPEN_HOUR, FarmShopSales.CLOSE_HOUR)
    })

    local soldLiters, soldMoney = FarmShopSales.getSoldToday(spec)
    table.insert(lines, {
        title = g_i18n:getText("farmShop_info_soldToday"),
        text = string.format(g_i18n:getText("farmShop_info_soldText"), g_i18n:formatVolume(soldLiters, 0),
            g_i18n:formatMoney(soldMoney, 0, true, false))
    })
end

function FarmShopInfo.addGoods(spec, lines)
    local numGoods = 0
    for _, fillTypeIndex in ipairs(FarmShopGoods.fillTypes) do
        local fillLevel = spec.storage:getFillLevel(fillTypeIndex)
        if fillLevel >= 1 then
            numGoods = numGoods + 1
            if numGoods == 1 then
                table.insert(lines, {title = g_i18n:getText("farmShop_info_stock"), accentuate = true})
            end
            if numGoods <= FarmShopInfo.MAX_GOODS then
                table.insert(lines, {
                    title = g_fillTypeManager:getFillTypeTitleByIndex(fillTypeIndex),
                    text = string.format(g_i18n:getText("farmShop_info_level"), g_i18n:formatVolume(fillLevel, 0),
                        g_i18n:formatMoney(FarmShopGoods.getPricePerLiter(fillTypeIndex) * 1000, 0, true, false))
                })
            end
        end
    end

    if numGoods == 0 then
        table.insert(lines, {title = g_i18n:getText("farmShop_info_stock"), text = g_i18n:getText("farmShop_info_empty")})
    elseif numGoods > FarmShopInfo.MAX_GOODS then
        table.insert(lines, {title = g_i18n:getText("farmShop_info_more"), text = tostring(numGoods - FarmShopInfo.MAX_GOODS)})
    end
end
