-- Area maths on the map (x, y). Heights play no role for the areas.

Geo = {}

--- Is (x, y) inside the polygon? Ray casting, points on the edge count at random.
function Geo.Inside(points, x, y)
    local inside = false
    local j = #points

    for i = 1, #points do
        local a, b = points[i], points[j]

        if (a.y > y) ~= (b.y > y) and x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x then
            inside = not inside
        end

        j = i
    end

    return inside
end

--- Distance from (x, y) to the segment a-b.
local function segmentDistance(x, y, a, b)
    local dx, dy = b.x - a.x, b.y - a.y
    local length = dx * dx + dy * dy
    local t = 0.0

    if length > 0.0 then
        t = math.max(0.0, math.min(1.0, ((x - a.x) * dx + (y - a.y) * dy) / length))
    end

    local px, py = a.x + t * dx - x, a.y + t * dy - y
    return math.sqrt(px * px + py * py)
end

--- Distance from (x, y) to the polygon; 0 when the point lies inside.
function Geo.Distance(points, x, y)
    if Geo.Inside(points, x, y) then return 0.0 end

    local best = math.huge
    local j = #points

    for i = 1, #points do
        local d = segmentDistance(x, y, points[j], points[i])
        if d < best then best = d end
        j = i
    end

    return best
end

--- Centre of the corners and the largest distance from there to a corner.
function Geo.Center(points)
    local sx, sy = 0.0, 0.0

    for _, p in ipairs(points) do
        sx, sy = sx + p.x, sy + p.y
    end

    local cx, cy = sx / #points, sy / #points
    local reach = 0.0

    for _, p in ipairs(points) do
        local d = math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2)
        if d > reach then reach = d end
    end

    return vec2(cx, cy), reach
end

--- Axis-aligned rectangle around the polygon.
function Geo.Bounds(points)
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge

    for _, p in ipairs(points) do
        if p.x < minX then minX = p.x end
        if p.y < minY then minY = p.y end
        if p.x > maxX then maxX = p.x end
        if p.y > maxY then maxY = p.y end
    end

    return { minX = minX, minY = minY, maxX = maxX, maxY = maxY }
end
