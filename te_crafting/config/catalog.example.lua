-- Example catalog, loaded only with `example = true` while the catalog of the settings is empty. Items of a fresh
-- ox_inventory or QBCore install; change the names when your server calls them differently.
return {
    limits = { active = 5, total = 10 },

    categories = {
        food = { label = 'Food', image = 'burger' },
        tools = { label = 'Tools', image = 'lockpick' },
    },

    recipes = {
        sandwich = {
            category = 'food',
            item = 'sandwich',
            count = 1,
            min = 1, max = 10,
            duration = 5,
            ingredients = {
                { item = 'bread', count = 1 },
            },
            variants = {
                { id = 'single', label = 'Sandwich' },
                { id = 'double', label = 'Two sandwiches, slower', count = 2, duration = 9 },
            },
        },
        lockpick = {
            category = 'tools',
            item = 'lockpick',
            min = 1, max = 5,
            duration = 8,
            chance = 75,
            ingredients = {
                { item = 'metalscrap', count = 2 },
                { item = 'plastic', count = 1 },
            },
        },
    },

    -- Both stand outside on the unmodified GTA map and bring their own object, so no map add-on is needed.
    workbenches = {
        example_kitchen = {
            label = 'Snack counter',
            coords = { x = 195.17, y = -933.77, z = 30.69 },
            heading = 140.0,
            model = 'prop_hotdogstand_01',
            categories = { 'food' },
            blip = true,
        },
        example_workshop = {
            label = 'Tool bench',
            coords = { x = 1088.67, y = -2001.43, z = 30.88 },
            heading = 140.0,
            model = 'prop_tool_bench02',
            categories = { 'tools' },
            extraRecipes = { 'sandwich' },
            noState = true,
            background = true,
        },
    },
}
