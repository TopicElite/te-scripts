-- Garage ids of the example garages that were renamed: German ones before they became English, and `cayo`, which
-- stands in El Burro Heights.
--
-- The id is the garage_id stored at every parked vehicle, impound record and hall slot, so servers that ran the
-- old example would see their vehicles vanish from every garage after the update. server/schema.lua moves the
-- rows once at start. An id the operator still uses in Config.Garages (a panel-generated or own file with the old
-- names) is theirs and stays untouched. Plain Lua without natives: src/test/lua/garage_legacy_ids_test.lua.

GarageLegacyIds = {}

GarageLegacyIds.MAP = {
    alamo_see                         = 'alamo_sea',
    cayo                              = 'el_burro_heights',
    flughafen                         = 'airport',
    flughafen_flugzeug                = 'airport_planes',
    grapeseed_hangar_flugzeug         = 'grapeseed_hangar_planes',
    hafen                             = 'port',
    impound_stadt                     = 'impound_city',
    pacific_bluffs_boot               = 'pacific_bluffs_boats',
    parkhaus                          = 'car_park',
    sandy_shores_hangar_flugzeug      = 'sandy_shores_hangar_planes',
    stadt                             = 'city',
    vespucci_helikopterplatz          = 'vespucci_helipad',
    vespucci_helikopterplatz_flugzeug = 'vespucci_helipad_planes',
}

--- The renames to apply for these garages: sorted list of { from = old, to = new }.
--- Nothing while a garage file failed to load or no garage is configured: then an old id the operator still uses
--- would look unused, and moving it would hide the vehicles once the file is fixed.
--- @param garages table Config.Garages after all garage files
--- @param broken boolean a garage file failed to load (GarageFilesBroken)
function GarageLegacyIds.plan(garages, broken)
    if broken or type(garages) ~= 'table' or next(garages) == nil then return {} end
    local out = {}
    for from, to in pairs(GarageLegacyIds.MAP) do
        if garages[from] == nil then out[#out + 1] = { from = from, to = to } end
    end
    table.sort(out, function(a, b) return a.from < b.from end)
    return out
end

--- One UPDATE for a table: `UPDATE [IGNORE] <tbl> SET garage_id = CASE … END WHERE garage_id IN (…)` and its
--- parameters, or nil when there is nothing to rename. IGNORE for tables whose key holds garage_id, so a row that
--- already exists under the new id keeps it instead of failing the whole statement.
--- @param tbl string quoted table name
function GarageLegacyIds.statement(tbl, plan, ignore)
    if #plan == 0 then return nil end
    local cases, marks, params, inParams = {}, {}, {}, {}
    for _, p in ipairs(plan) do
        cases[#cases + 1] = 'WHEN ? THEN ?'
        params[#params + 1] = p.from
        params[#params + 1] = p.to
        marks[#marks + 1] = '?'
        inParams[#inParams + 1] = p.from
    end
    for _, v in ipairs(inParams) do params[#params + 1] = v end
    local sql = ('UPDATE %s%s SET `garage_id` = CASE `garage_id` %s END WHERE `garage_id` IN (%s)')
        :format(ignore and 'IGNORE ' or '', tbl, table.concat(cases, ' '), table.concat(marks, ', '))
    return sql, params
end
