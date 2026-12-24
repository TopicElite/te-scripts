-- Date and time patterns of te_hud (te_hud/shared/datetime.lua) outside of FiveM: by language, presets, own patterns.
-- Start from the repository root: lua5.3 src/test/lua/tehud_datetime_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    print((ok and "ok   " or "FAILED: ") .. what)
end

dofile("te_hud/shared/datetime.lua")

local function is(kind, value, locale, pattern, valid)
    local got, ok = DateTime.resolve(kind, value, locale)
    check(got == pattern and ok == valid, ("%s %s (%s): %s"):format(kind, tostring(value), tostring(locale), tostring(got)))
end

is("date", "auto", "de", "DD.MM.YYYY", true)
is("date", "auto", "de-AT", "DD.MM.YYYY", true)
is("date", "auto", "en", "YYYY-MM-DD", true)
is("date", "auto", "en-US", "MM/DD/YYYY", true)
is("date", "auto", " en_US ", "MM/DD/YYYY", true)
is("date", "auto", "en-GB", "YYYY-MM-DD", true)
is("date", nil, nil, "YYYY-MM-DD", true)
is("time", "auto", "de", "HH:mm", true)
is("time", "auto", "en", "HH:mm", true)
is("time", "auto", "en-US", "h:mm A", true)

is("date", "iso", "de", "YYYY-MM-DD", true)
is("date", "EU", "en", "DD.MM.YYYY", true)
is("date", "us", "de", "MM/DD/YYYY", true)
is("time", "12h", "de", "h:mm A", true)
is("time", "24H", "en-US", "HH:mm", true)

is("date", "DD/MM/YYYY", "en", "DD/MM/YYYY", true)
is("date", "D. M. YY", "de", "D. M. YY", true)
is("time", "HH.mm", "en", "HH.mm", true)

-- unusable: 'auto' applies and the caller warns
is("date", "dd.mm.yyyy", "de", "DD.MM.YYYY", false)
is("date", "HH:mm", "en", "YYYY-MM-DD", false)
is("date", "/", "en", "YYYY-MM-DD", false)
is("date", 5, "en", "YYYY-MM-DD", false)
is("time", "HH:mm Uhr", "de", "HH:mm", false)
is("time", ("HH:mm "):rep(10), "de", "HH:mm", false)
is("time", "12h", nil, "h:mm A", true)

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
print("all checks passed")
