-- FarmShopDisplay
-- Shows the stock on the shop furniture: heaps in the crates follow the fill level, boxes on
-- the shelf appear one by one as the stock grows. Runs on clients only.
-- OGW

FarmShopDisplay = {}

function FarmShopDisplay.init(spec)
    spec.displayItems = {}
    spec.displayListener = nil
    spec.displayRunning = false
    spec.displayStopped = false
end

function FarmShopDisplay.load(shop, spec, xmlFile, key)
    if not shop.isClient then
        return
    end

    for fillTypeIndex, fillPlane in pairs(spec.storage.fillPlanes) do
        fillPlane:setFillType(fillTypeIndex)
    end

    xmlFile:iterate(key .. ".display.item", function(_, itemKey)
        local node = xmlFile:getValue(itemKey .. "#node", nil, shop.components, shop.i3dMappings)
        if node == nil then
            Logging.xmlWarning(xmlFile, "Missing node for '%s'", itemKey)
            return
        end

        local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(xmlFile:getValue(itemKey .. "#fillType"))
        if fillTypeIndex == nil or not spec.storage:getIsFillTypeSupported(fillTypeIndex) then
            setVisibility(node, false)
            return
        end

        local steps = {}
        for index = 0, getNumOfChildren(node) - 1 do
            table.insert(steps, getChildAt(node, index))
        end
        spec.displayItems[fillTypeIndex] = steps
        FarmShopDisplay.updateItem(spec, fillTypeIndex)
    end)

    spec.displayListener = function(fillTypeIndex)
        FarmShopDisplay.onFillLevelChanged(shop, spec, fillTypeIndex)
    end
    spec.storage:addFillLevelChangedListeners(spec.displayListener)
end

function FarmShopDisplay.delete(spec)
    if spec.displayListener ~= nil and spec.storage ~= nil then
        spec.storage:removeFillLevelChangedListeners(spec.displayListener)
    end

    spec.displayListener = nil
    spec.displayItems = {}
end

function FarmShopDisplay.updateItem(spec, fillTypeIndex)
    local steps = spec.displayItems[fillTypeIndex]
    if steps == nil then
        return
    end

    local fillLevel = spec.storage:getFillLevel(fillTypeIndex)
    local capacity = spec.storage:getCapacity(fillTypeIndex)
    local visibleSteps = 0
    if fillLevel > 0 and capacity > 0 then
        visibleSteps = math.ceil(math.min(fillLevel / capacity, 1) * #steps)
    end

    for index, step in ipairs(steps) do
        setVisibility(step, index <= visibleSteps)
    end
end

function FarmShopDisplay.onFillLevelChanged(shop, spec, fillTypeIndex)
    if spec.displayStopped then
        return
    end

    if spec.displayRunning then
        spec.displayRunning = false
        spec.displayStopped = true
        Logging.warning("FarmShop: stock display of '%s' stopped after an error", shop:getName())
        return
    end

    spec.displayRunning = true
    FarmShopDisplay.updateItem(spec, fillTypeIndex)
    spec.displayRunning = false
end
