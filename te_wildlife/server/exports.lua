-- Exports for other resources.

--- Does the player (server id or character id) hold a license of this type? 'hunting' follows Config.LicenseRule
--- (license script, item or both; the item only counts for a player who is online), the others come from te_bridge.
exports('HasLicense', function(who, licenseType)
    return Licenses.Has(who, licenseType)
end)

--- Is the species protected right now?
exports('IsProtected', function(speciesId)
    return Protection.IsProtected(speciesId)
end)
