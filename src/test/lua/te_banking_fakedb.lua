-- A small SQL engine in plain Lua for te_banking_money_test.lua: just the statements the server files of te_banking
-- send (INSERT, UPDATE with one JOIN, DELETE, SELECT with joins, subquery, ORDER BY, LIMIT), so the real files run
-- against tables. NULL is nil; a comparison with NULL is false, as in SQL.
-- FakeDb.new(uniques) → { tables, exec(sql, params) }; exec returns rows, the changed rows or the new id.

local FakeDb = {}

-- ---- tokens ----

local function lex(sql)
    local out, i = {}, 1
    while i <= #sql do
        local rest = sql:sub(i)
        local space = rest:match("^%s+")
        local word = rest:match("^[%a_][%w_]*")
        local quoted = rest:match("^`([^`]*)`")
        local str = rest:match("^'([^']*)'")
        local num = rest:match("^%d+")
        local op = rest:match("^<>") or rest:match("^<=") or rest:match("^>=") or rest:match("^[%(%),%?=<>%+%-%*%.]")
        if space then i = i + #space
        elseif word then out[#out + 1] = { "word", word } i = i + #word
        elseif quoted then out[#out + 1] = { "name", quoted } i = i + #quoted + 2
        elseif str then out[#out + 1] = { "str", str } i = i + #str + 2
        elseif num then out[#out + 1] = { "num", math.tointeger(tonumber(num)) } i = i + #num
        elseif op then out[#out + 1] = { "op", op } i = i + #op
        else error("fakedb: cannot read: " .. rest:sub(1, 40)) end
    end
    return out
end

-- ---- parser: expressions become functions of an environment { alias → row } ----

local P = {}
P.__index = P

function P:peek(value)
    local t = self.list[self.at]
    return t ~= nil and (t[1] == "word" or t[1] == "op") and t[2]:upper() == value
end
function P:take(value)
    if self:peek(value) then self.at = self.at + 1 return true end
    return false
end
function P:need(value)
    if not self:take(value) then
        local t = self.list[self.at]
        error(("fakedb: expected %s, got %s in %s"):format(value, t and tostring(t[2]) or "end", self.sql))
    end
end
function P:name()
    local t = self.list[self.at]
    if not t or (t[1] ~= "word" and t[1] ~= "name") then error("fakedb: name expected in " .. self.sql) end
    self.at = self.at + 1
    return t[2]
end

local function truth(v) return v ~= nil and v ~= false and v ~= 0 end

local FUNCTIONS = {
    GREATEST = function(a, b) return math.max(a, b) end,
    LEAST = function(a, b) return math.min(a, b) end,
    CONCAT = function(a, b) return tostring(a) .. tostring(b) end,
    SHA2 = function(a) return "hash:" .. a end,
}

local function lookup(env, alias, column)
    if alias then return env[alias] and env[alias][column] end
    for _, row in ipairs(env) do if row[column] ~= nil then return row[column] end end
    return nil
end

function P:primary()
    local t = self.list[self.at]
    if self:take("?") then
        self.params = self.params + 1
        local n = self.params
        return function() return self.values[n] end
    end
    if self:take("(") then
        if self:peek("SELECT") then
            local select = self:select()
            self:need(")")
            return function(env)
                local row = select(env)[1]
                if not row then return nil end
                local _, value = next(row)
                return value
            end
        end
        local e = self:expr()
        self:need(")")
        return e
    end
    if t[1] == "num" or t[1] == "str" then
        self.at = self.at + 1
        return function() return t[2] end
    end
    if self:take("NULL") then return function() return nil end end
    local first = self:name()
    if self:take("(") then
        local fn, args = FUNCTIONS[first:upper()], {}
        if first:upper() == "COUNT" then
            self:need("*") self:need(")")
            self.count = true
            return function(env) return env.count end
        end
        if not fn then error("fakedb: function " .. first) end
        repeat args[#args + 1] = self:expr() until not self:take(",")
        self:need(")")
        return function(env)
            local v = {}
            for i, a in ipairs(args) do v[i] = a(env) if v[i] == nil then return nil end end
            return fn(table.unpack(v))
        end
    end
    local alias, column = nil, first
    if self:take(".") then alias, column = first, self:name() end
    return function(env) return lookup(env, alias, column) end
end

function P:sum()
    local left = self:primary()
    while self:peek("+") or self:peek("-") do
        local minus = self:take("-") or not self:take("+")
        local a, b = left, self:primary()
        left = function(env)
            local x, y = a(env), b(env)
            if x == nil or y == nil then return nil end
            return minus and x - y or x + y
        end
    end
    return left
end

local COMPARE = {
    ["="] = function(a, b) return a == b end, ["<>"] = function(a, b) return a ~= b end,
    ["<"] = function(a, b) return a < b end, [">"] = function(a, b) return a > b end,
    ["<="] = function(a, b) return a <= b end, [">="] = function(a, b) return a >= b end,
}

function P:comparison()
    local left = self:sum()
    if self:take("IS") then
        local negate = self:take("NOT")
        self:need("NULL")
        return function(env) return (left(env) == nil) ~= negate end
    end
    if self:take("IN") then
        self:need("(")
        local list = {}
        repeat list[#list + 1] = self:expr() until not self:take(",")
        self:need(")")
        return function(env)
            local v = left(env)
            for _, e in ipairs(list) do if v ~= nil and e(env) == v then return true end end
            return false
        end
    end
    for op, fn in pairs(COMPARE) do
        if self:take(op) then
            local right = self:sum()
            return function(env)
                local a, b = left(env), right(env)
                if a == nil or b == nil then return nil end
                return fn(a, b)
            end
        end
    end
    return left
end

function P:conjunction()
    local left = self:comparison()
    while self:take("AND") do
        local a, b = left, self:comparison()
        left = function(env) return truth(a(env)) and truth(b(env)) end
    end
    return left
end

function P:expr()
    local left = self:conjunction()
    while self:take("OR") do
        local a, b = left, self:conjunction()
        left = function(env) return truth(a(env)) or truth(b(env)) end
    end
    return left
end

local STOP = { SET = 1, WHERE = 1, JOIN = 1, LEFT = 1, ORDER = 1, LIMIT = 1, ON = 1, VALUES = 1 }

--- table [alias] {[LEFT] JOIN table [alias] ON expr}
function P:from()
    local sources = {}
    local function source(left)
        local tbl = self:name()
        local t = self.list[self.at]
        local alias = t and t[1] == "word" and not STOP[t[2]:upper()] and self:name() or tbl
        return { table = tbl, alias = alias, left = left }
    end
    sources[1] = source(false)
    while self:peek("JOIN") or self:peek("LEFT") do
        local left = self:take("LEFT")
        self:need("JOIN")
        local s = source(left)
        self:need("ON")
        s.on = self:expr()
        sources[#sources + 1] = s
    end
    return sources
end

function P:tail()
    local where = self:take("WHERE") and self:expr() or nil
    local order, limit = {}, nil
    if self:take("ORDER") then
        self:need("BY")
        repeat
            local e = self:expr()
            order[#order + 1] = { e, self:take("DESC") }
        until not self:take(",")
    end
    if self:take("LIMIT") then limit = self:primary() end
    return where, order, limit
end

--- The environments that match, in order. outer = environment of the statement around a subquery.
function P:matches(sources, where, order, limit, outer)
    local envs = { {} }
    if outer then for k, v in pairs(outer) do if type(k) == "string" then envs[1][k] = v end end end
    for _, s in ipairs(sources) do
        local nextEnvs = {}
        for _, env in ipairs(envs) do
            local any = false
            local function with(row)
                local e = {}
                for k, v in pairs(env) do e[k] = v end
                e[#e + 1], e[s.alias] = row, row
                return e
            end
            for _, row in ipairs(self.db.tables[s.table] or error("fakedb: no table " .. s.table)) do
                local e = with(row)
                if not s.on or truth(s.on(e)) then any = true nextEnvs[#nextEnvs + 1] = e end
            end
            if s.left and not any then nextEnvs[#nextEnvs + 1] = with({}) end
        end
        envs = nextEnvs
    end
    local out = {}
    for i, env in ipairs(envs) do
        if not where or truth(where(env)) then env.position = i out[#out + 1] = env end
    end
    if order[1] then
        table.sort(out, function(a, b)
            for _, o in ipairs(order) do
                local x, y = o[1](a), o[1](b)
                if type(x) == "boolean" then x, y = x and 1 or 0, y and 1 or 0 end
                if x ~= y then
                    if x == nil then return not o[2] end
                    if y == nil then return o[2] end
                    if o[2] then return x > y end
                    return x < y
                end
            end
            return a.position < b.position
        end)
    end
    local max = limit and limit({})
    while max and #out > max do out[#out] = nil end
    return out
end

function P:select()
    self:need("SELECT")
    local items = {}
    repeat
        local start = self.at
        local e = self:expr()
        local label = self.list[self.at - 1][2]
        if self:take("AS") then label = self:name() elseif self.at - start > 3 then label = "value" end
        items[#items + 1] = { e, tostring(label) }
    until not self:take(",")
    local count = self.count
    self:need("FROM")
    local sources = self:from()
    local where, order, limit = self:tail()
    return function(outer)
        local envs = self:matches(sources, where, order, limit, outer)
        if count then envs = { { count = #envs } } end
        local rows = {}
        for i, env in ipairs(envs) do
            rows[i] = {}
            for _, item in ipairs(items) do rows[i][item[2]] = item[1](env) end
        end
        return rows
    end
end

-- ---- statements ----

local function assignable(db, name, row, uniques)
    for _, columns in ipairs(uniques[name] or {}) do
        for _, other in ipairs(db.tables[name]) do
            local same = other ~= row
            for _, c in ipairs(columns) do same = same and row[c] ~= nil and other[c] == row[c] end
            if same then error("Duplicate entry for " .. table.concat(columns, "+"), 0) end
        end
    end
end

function FakeDb.new(names, uniques, defaults)
    local db = { tables = {}, sequence = 0 }
    for _, name in ipairs(names) do db.tables[name] = {} end

    function db.exec(sql, params)
        local p = setmetatable({ list = lex(sql), at = 1, params = 0, values = params or {}, db = db, sql = sql }, P)
        local result
        if p:peek("SELECT") then
            result = p:select()()
        elseif p:take("INSERT") then
            p:need("INTO")
            local name = p:name()
            local columns, row = {}, {}
            p:need("(")
            repeat columns[#columns + 1] = p:name() until not p:take(",")
            p:need(")") p:need("VALUES") p:need("(")
            for k, v in pairs(defaults[name] or {}) do row[k] = v end
            for i, column in ipairs(columns) do
                if i > 1 then p:need(",") end
                row[column] = p:expr()({})
            end
            p:need(")")
            assignable(db, name, row, uniques)
            db.sequence = db.sequence + 1
            row.id = db.sequence
            table.insert(db.tables[name], row)
            result = row.id
        elseif p:take("UPDATE") then
            local sources = p:from()
            p:need("SET")
            local sets = {}
            repeat
                local alias, column = nil, p:name()
                if p:take(".") then alias, column = column, p:name() end
                p:need("=")
                sets[#sets + 1] = { alias or sources[1].alias, column, p:expr() }
            until not p:take(",")
            local where, order, limit = p:tail()
            local changed, n = {}, 0
            for _, env in ipairs(p:matches(sources, where, order, limit)) do
                local values = {}
                for i, s in ipairs(sets) do values[i] = { s[3](env) } end
                for i, s in ipairs(sets) do
                    local row, value = env[s[1]], values[i][1]
                    if row[s[2]] ~= value then
                        local before = row[s[2]]
                        row[s[2]] = value
                        local ok, err = pcall(assignable, db, sources[1].table, row, uniques)
                        if not ok then row[s[2]] = before error(err, 0) end
                        changed[row] = true
                    end
                end
                -- FXServer's driver counts the rows found, not only those with a new value
                for _, s in ipairs(sets) do changed[env[s[1]]] = true end
            end
            for _ in pairs(changed) do n = n + 1 end
            result = n
        elseif p:take("DELETE") then
            p:need("FROM")
            local sources = p:from()
            local where, order, limit = p:tail()
            local gone = {}
            for _, env in ipairs(p:matches(sources, where, order, limit)) do gone[env[sources[1].alias]] = true end
            local kept, n = {}, 0
            for _, row in ipairs(db.tables[sources[1].table]) do
                if gone[row] then n = n + 1 else kept[#kept + 1] = row end
            end
            db.tables[sources[1].table] = kept
            result = n
        else
            error("fakedb: statement " .. sql)
        end
        if p.at <= #p.list then error(("fakedb: rest '%s' in %s"):format(tostring(p.list[p.at][2]), sql)) end
        return result
    end
    return db
end

return FakeDb
