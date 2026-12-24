-- Plot geometry: a plot is a polygon of points { x, y } in the plane, plus a height
-- from minZ to maxZ. The same functions run on the server (may something stand here?)
-- and on the client (am I standing on the plot?).
--
-- A polygon may have concave corners, but must not cross itself.

Geometry = {}

--- Is the point inside the polygon? Counts how often a ray to the right crosses an
--- edge: odd means inside.
function Geometry.Inside(points, x, y)
    local inside = false
    local count = #points
    local j = count

    for i = 1, count do
        local a, b = points[i], points[j]

        if (a.y > y) ~= (b.y > y) and x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x then
            inside = not inside
        end

        j = i
    end

    return inside
end

--- Area of the polygon in square metres.
function Geometry.Area(points)
    local sum = 0
    local count = #points
    local j = count

    for i = 1, count do
        sum = sum + (points[j].x * points[i].y - points[i].x * points[j].y)
        j = i
    end

    return math.abs(sum) / 2
end

local function side(ax, ay, bx, by, cx, cy)
    return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
end

--- Do the segments a-b and c-d cross? Touching at an end point does not count.
local function crosses(a, b, c, d)
    local d1 = side(c.x, c.y, d.x, d.y, a.x, a.y)
    local d2 = side(c.x, c.y, d.x, d.y, b.x, b.y)
    local d3 = side(a.x, a.y, b.x, b.y, c.x, c.y)
    local d4 = side(a.x, a.y, b.x, b.y, d.x, d.y)

    return ((d1 > 0 and d2 < 0) or (d1 < 0 and d2 > 0)) and ((d3 > 0 and d4 < 0) or (d3 < 0 and d4 > 0))
end

--- Does the outline of the polygon cross itself? Then it has no well-defined inside.
function Geometry.SelfCrossing(points)
    local count = #points
    if count < 4 then return false end

    for i = 1, count do
        local a, b = points[i], points[i % count + 1]

        -- Only edges that are neither adjacent nor the same.
        for j = i + 2, count do
            if not (i == 1 and j == count) then
                if crosses(a, b, points[j], points[j % count + 1]) then return true end
            end
        end
    end

    return false
end

--- Would a new edge from the last point to (x, y) cross an existing one? For the
--- preview while drawing: the closing edge to the first point does not count yet.
function Geometry.WouldCross(points, x, y)
    local count = #points
    if count < 3 then return false end

    local from, to = points[count], { x = x, y = y }

    for i = 1, count - 2 do
        if crosses(from, to, points[i], points[i + 1]) then return true end
    end

    return false
end

--- A circle enclosing the polygon: centre of the bounding rectangle and the distance
--- to the farthest corner. Not the smallest circle, but cheap, and it only serves as a
--- pre-check.
function Geometry.Circle(points)
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge

    for i = 1, #points do
        local p = points[i]

        if p.x < minX then minX = p.x end
        if p.x > maxX then maxX = p.x end
        if p.y < minY then minY = p.y end
        if p.y > maxY then maxY = p.y end
    end

    local cx, cy = (minX + maxX) / 2, (minY + maxY) / 2
    local radius = 0

    for i = 1, #points do
        local dx, dy = points[i].x - cx, points[i].y - cy
        local dist = math.sqrt(dx * dx + dy * dy)

        if dist > radius then radius = dist end
    end

    return cx, cy, radius
end

--- Distance of a point to the outline of the polygon, in the plane. Inside it is 0.
function Geometry.Distance(points, x, y)
    if Geometry.Inside(points, x, y) then return 0.0 end

    local best = math.huge
    local count = #points
    local j = count

    for i = 1, count do
        local a, b = points[j], points[i]
        local ex, ey = b.x - a.x, b.y - a.y
        local len = ex * ex + ey * ey
        local t = len > 0 and ((x - a.x) * ex + (y - a.y) * ey) / len or 0

        if t < 0 then t = 0 elseif t > 1 then t = 1 end

        local dx, dy = x - (a.x + ex * t), y - (a.y + ey * t)
        local dist = math.sqrt(dx * dx + dy * dy)

        if dist < best then best = dist end

        j = i
    end

    return best
end
