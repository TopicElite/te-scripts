(() => {
    const app = document.getElementById('app');
    const stationList = document.getElementById('stationList');
    const deliveryList = document.getElementById('deliveryList');
    const confirmBtn = document.getElementById('confirmBtn');
    const closeBtn = document.getElementById('closeBtn');
    const testModeToggle = document.getElementById('testModeToggle');
    const totalValueEl = document.getElementById('totalValue');
    const canvas = document.getElementById('routeMap');
    const ctx = canvas.getContext('2d');

    /** @type {{id:string,label:string,chance:number,x:number,y:number}[]} */
    let stations = [];
    /** @type {string[]} chosen stations in the order of clicks */
    let selectedOrder = [];
    /** @type {number[]} levels: levels[0] = start value, levels[N] = value after N stations with a case (Config.Levels) */
    let levels = [];
    /** @type {{id:string,label:string,x:number,y:number}[]} */
    let deliveryPoints = [];
    /** @type {string|null} exactly ONE delivery point (Config.DeliveryPoints) */
    let selectedDeliveryId = null;

    // The map image of the operator (Config.Map.image), drawn into the canvas (ctx.drawImage) so zoom, pan,
    // station points and route share one coordinate system. Without one the planner draws a neutral grid
    // over the same world area and the game shows the places as blips on the pause menu map.
    let mapImage = null;
    const MAP_CONFIG = { worldMinX: -4151, worldMaxX: 4854, worldMinY: -5104, worldMaxY: 8415 };
    const hintEl = document.getElementById('mapHint');

    function setMap(map) {
        map = map || {};
        const b = map.bounds || {};
        MAP_CONFIG.worldMinX = Number(b.minX ?? MAP_CONFIG.worldMinX);
        MAP_CONFIG.worldMaxX = Number(b.maxX ?? MAP_CONFIG.worldMaxX);
        MAP_CONFIG.worldMinY = Number(b.minY ?? MAP_CONFIG.worldMinY);
        MAP_CONFIG.worldMaxY = Number(b.maxY ?? MAP_CONFIG.worldMaxY);
        if (typeof map.image === 'string' && map.image !== '') {
            if (!mapImage || mapImage.dataset.src !== map.image) {
                mapImage = new Image();
                mapImage.dataset.src = map.image;
                mapImage.onload = () => renderMap();
                mapImage.src = map.image;
            }
        } else {
            mapImage = null;
        }
        hintEl.classList.toggle('hidden', mapImage !== null);
    }

    function hasImage() {
        return mapImage !== null && mapImage.complete && mapImage.naturalWidth > 0;
    }

    // Zoom and pan of the map canvas; scale 1 = fitted to the canvas (like background-size: cover).
    const view = { scale: 1, offsetX: 0, offsetY: 0 };
    const MIN_ZOOM = 1;
    const MAX_ZOOM = 6;
    // Without an image (or before it loaded) the drawing area has the proportions of the world area.
    function imageSize() {
        if (hasImage()) return { imgW: mapImage.naturalWidth, imgH: mapImage.naturalHeight };
        return {
            imgW: MAP_CONFIG.worldMaxX - MAP_CONFIG.worldMinX,
            imgH: MAP_CONFIG.worldMaxY - MAP_CONFIG.worldMinY,
        };
    }

    function resourceName() {
        return (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'te_transport';
    }

    function post(name, data) {
        return fetch(`https://${resourceName()}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).catch(() => {});
    }

    // Currency and number format come from the UI theme (te_bridge), the language from the locale file.
    function formatMoney(n) {
        return TEUI.fmt.money(n, { decimals: 0 });
    }

    let texts = {};

    function text(key, fallback) {
        return typeof texts[key] === 'string' ? texts[key] : fallback;
    }

    // Colours of the canvas drawing follow the theme tokens, read when drawing so a new accent applies at once.
    function token(name, fallback) {
        const v = getComputedStyle(document.documentElement).getPropertyValue(name).trim();
        return v || fallback;
    }

    // A list row: a te-item that works with the keyboard as well (Tab, Enter, Space).
    function listItem(extraClass, selected, marker, title, sub, onPick) {
        const li = document.createElement('li');
        li.className = 'te-item ' + extraClass + (selected ? ' is-selected' : '');
        li.tabIndex = 0;
        li.setAttribute('role', 'button');
        li.setAttribute('aria-pressed', selected ? 'true' : 'false');

        const order = document.createElement('span');
        order.className = 'te-item__icon trp-order';
        if (marker === true) order.innerHTML = TEIcons.get('check');
        else order.textContent = marker;

        const main = document.createElement('span');
        main.className = 'te-item__main';
        const name = document.createElement('div');
        name.className = 'te-item__title';
        name.textContent = title;
        const line = document.createElement('div');
        line.className = 'te-item__sub';
        line.textContent = sub;
        main.appendChild(name);
        main.appendChild(line);

        li.appendChild(order);
        li.appendChild(main);
        li.addEventListener('click', () => onPick(false));
        li.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                onPick(true);
            }
        });
        return li;
    }

    // Re-rendering a list replaces its rows; keep the keyboard focus on the row that was picked.
    function refocus(list, index, byKey) {
        if (!byKey) return;
        const row = list.children[index];
        if (row) row.focus();
    }

    // The value does NOT depend on which stations are chosen, only on HOW MANY (levels), capped at the
    // highest level when more stations are chosen than there are levels.
    function estimatedValue() {
        if (levels.length === 0) return 0;
        const idx = Math.min(selectedOrder.length, levels.length - 1);
        return levels[idx];
    }

    function renderStationList() {
        stationList.innerHTML = '';

        const chance = text('ui_chance', 'Success chance: %s%');
        stations.forEach((s, i) => {
            const idx = selectedOrder.indexOf(s.id);
            stationList.appendChild(listItem('trp-station', idx >= 0, idx >= 0 ? String(idx + 1) : '', s.label,
                chance.replace('%s', TEUI.fmt.number(s.chance)), (byKey) => {
                    toggleStation(s.id);
                    refocus(stationList, i, byKey);
                }));
        });
    }

    function renderDeliveryList() {
        deliveryList.innerHTML = '';

        const sub = text('ui_delivery_point', 'Delivery point');
        deliveryPoints.forEach((p, i) => {
            const selected = p.id === selectedDeliveryId;
            deliveryList.appendChild(listItem('trp-delivery', selected, selected ? true : '', p.label, sub, (byKey) => {
                selectDelivery(p.id);
                refocus(deliveryList, i, byKey);
            }));
        });
    }

    // Single choice: clicking the active point again does NOT unselect it; without a delivery point no route
    // can be confirmed (test runs end at the bank employee too).
    function selectDelivery(id) {
        selectedDeliveryId = id;
        renderDeliveryList();
        renderMap();
        updateFooter();
    }

    function toggleStation(id) {
        const idx = selectedOrder.indexOf(id);
        if (idx >= 0) {
            selectedOrder.splice(idx, 1);
        } else {
            selectedOrder.push(id);
        }
        renderStationList();
        renderMap();
        updateFooter();
    }

    function updateFooter() {
        totalValueEl.textContent = formatMoney(estimatedValue());
        const noStations = selectedOrder.length === 0 && !testModeToggle.checked;
        confirmBtn.disabled = noStations || !selectedDeliveryId;
    }

    // Couple the canvas resolution to the real CSS size of the element (not the fixed width/height
    // attributes), or the 420x420 square is squeezed into the column. devicePixelRatio for sharp lines.
    function resizeCanvasToDisplaySize() {
        const rect = canvas.getBoundingClientRect();
        const dpr = window.devicePixelRatio || 1;
        const w = Math.max(1, Math.round(rect.width * dpr));
        const h = Math.max(1, Math.round(rect.height * dpr));
        if (canvas.width !== w || canvas.height !== h) {
            canvas.width = w;
            canvas.height = h;
        }
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        return { w: rect.width, h: rect.height };
    }

    // Conversion of GTA world coordinates to a fraction (0..1) of the map image: the world area the image
    // shows, from Config.Map.bounds. The defaults cover the whole map (the values of the live map of the
    // TE Admin Panel, static/js/livemap.js).
    function worldToFraction(x, y) {
        const fx = (x - MAP_CONFIG.worldMinX) / (MAP_CONFIG.worldMaxX - MAP_CONFIG.worldMinX);
        const fy = (MAP_CONFIG.worldMaxY - y) / (MAP_CONFIG.worldMaxY - MAP_CONFIG.worldMinY);
        return { fx, fy };
    }

    function clampNum(n, min, max) {
        return Math.min(max, Math.max(min, n));
    }

    // Position and size of the map image on the canvas for the current zoom and pan. view.scale 1 =
    // fitted (like background-size: cover); view.offsetX/Y move the image, which always fills the canvas.
    function getMapTransform(w, h) {
        const { imgW, imgH } = imageSize();
        const baseScale = Math.max(w / imgW, h / imgH);
        const scale = baseScale * view.scale;
        const drawW = imgW * scale;
        const drawH = imgH * scale;
        const drawX = (w - drawW) / 2 + view.offsetX;
        const drawY = (h - drawH) / 2 + view.offsetY;
        return { imgW, imgH, scale, drawW, drawH, drawX, drawY };
    }

    // Pan limits: the image never gets smaller than the canvas (no empty border left/right or top/bottom).
    function clampView(w, h) {
        const { imgW, imgH } = imageSize();
        const scale = Math.max(w / imgW, h / imgH) * view.scale;
        const drawW = imgW * scale;
        const drawH = imgH * scale;
        const maxOffsetX = Math.max(0, (drawW - w) / 2);
        const maxOffsetY = Math.max(0, (drawH - h) / 2);
        view.offsetX = clampNum(view.offsetX, -maxOffsetX, maxOffsetX);
        view.offsetY = clampNum(view.offsetY, -maxOffsetY, maxOffsetY);
    }

    // Zooms around the given canvas-local mouse position: the world point under the cursor stays put.
    function zoomAt(mouseX, mouseY, w, h, factor) {
        const before = getMapTransform(w, h);
        const imgX = (mouseX - before.drawX) / before.scale;
        const imgY = (mouseY - before.drawY) / before.scale;

        view.scale = clampNum(view.scale * factor, MIN_ZOOM, MAX_ZOOM);

        const { imgW, imgH } = imageSize();
        const newScale = Math.max(w / imgW, h / imgH) * view.scale;
        const drawW = imgW * newScale;
        const drawH = imgH * newScale;

        const wantedDrawX = mouseX - imgX * newScale;
        const wantedDrawY = mouseY - imgY * newScale;
        view.offsetX = wantedDrawX - (w - drawW) / 2;
        view.offsetY = wantedDrawY - (h - drawH) / 2;

        clampView(w, h);
    }

    // Neutral background without a map image: a grid every 1000 world units.
    function drawGrid(t) {
        ctx.save();
        ctx.fillStyle = token('--te-sunk', '#0c0d0c');
        ctx.fillRect(t.drawX, t.drawY, t.drawW, t.drawH);
        ctx.strokeStyle = token('--te-line', 'rgba(240,241,239,0.075)');
        ctx.lineWidth = 1;
        const step = 1000;
        for (let x = Math.ceil(MAP_CONFIG.worldMinX / step) * step; x <= MAP_CONFIG.worldMaxX; x += step) {
            const { fx } = worldToFraction(x, 0);
            const px = t.drawX + fx * t.drawW;
            ctx.beginPath(); ctx.moveTo(px, t.drawY); ctx.lineTo(px, t.drawY + t.drawH); ctx.stroke();
        }
        for (let y = Math.ceil(MAP_CONFIG.worldMinY / step) * step; y <= MAP_CONFIG.worldMaxY; y += step) {
            const { fy } = worldToFraction(0, y);
            const py = t.drawY + fy * t.drawH;
            ctx.beginPath(); ctx.moveTo(t.drawX, py); ctx.lineTo(t.drawX + t.drawW, py); ctx.stroke();
        }
        ctx.restore();
    }

    function renderMap() {
        const { w, h } = resizeCanvasToDisplaySize();
        ctx.clearRect(0, 0, w, h);

        const t = getMapTransform(w, h);
        if (hasImage()) {
            ctx.drawImage(mapImage, t.drawX, t.drawY, t.drawW, t.drawH);
        } else {
            drawGrid(t);
        }

        const colors = {
            route: token('--te-accent', '#9fb0c6'),
            station: token('--te-fg-3', '#9c9e98'),
            delivery: token('--te-info', '#6a9fd4'),
            label: token('--te-fg', '#f0f1ef'),
        };

        const project = (s) => {
            const { fx, fy } = worldToFraction(s.x, s.y);
            return { x: t.drawX + fx * t.drawW, y: t.drawY + fy * t.drawH };
        };

        // The label would leave the canvas at the right or bottom edge: flip it to the other side of the point.
        const drawLabel = (text, p) => {
            const textWidth = ctx.measureText(text).width;
            const flipX = p.x + 10 + textWidth > w - 4;
            const flipY = p.y < 14;
            const tx = flipX ? p.x - 10 - textWidth : p.x + 10;
            const ty = flipY ? p.y + 16 : p.y + 4;

            // A dark outline, or it is hard to read over light parts of the map (green, water).
            ctx.lineWidth = 3;
            ctx.strokeStyle = 'rgba(0,0,0,0.75)';
            ctx.strokeText(text, tx, ty);
            ctx.fillStyle = colors.label;
            ctx.fillText(text, tx, ty);
        };

        // Route line between the chosen stations (order of clicks)
        if (selectedOrder.length > 1) {
            ctx.strokeStyle = colors.route;
            ctx.lineWidth = 2;
            ctx.beginPath();
            selectedOrder.forEach((id, i) => {
                const s = stations.find((st) => st.id === id);
                if (!s) return;
                const p = project(s);
                if (i === 0) ctx.moveTo(p.x, p.y); else ctx.lineTo(p.x, p.y);
            });
            ctx.stroke();
        }

        // Station points
        ctx.font = '600 12px ' + token('--te-font', 'sans-serif');
        stations.forEach((s) => {
            const p = project(s);
            const selected = selectedOrder.includes(s.id);

            ctx.beginPath();
            ctx.arc(p.x, p.y, selected ? 7 : 5, 0, Math.PI * 2);
            ctx.fillStyle = selected ? colors.route : colors.station;
            ctx.fill();
            ctx.lineWidth = 2;
            ctx.strokeStyle = 'rgba(0,0,0,0.5)';
            ctx.stroke();

            // Only chosen stations get a label: with one at every point the names overlapped in the dense city.
            // The names of the others stay in the list on the left, as with the delivery points below.
            if (selected) drawLabel(s.label, p);
        });

        // Delivery points: drawn as diamonds, unlike the round stations; the chosen one filled and larger.
        deliveryPoints.forEach((dp) => {
            const p = project(dp);
            const selected = dp.id === selectedDeliveryId;
            const r = selected ? 8 : 6;

            ctx.beginPath();
            ctx.moveTo(p.x, p.y - r);
            ctx.lineTo(p.x + r, p.y);
            ctx.lineTo(p.x, p.y + r);
            ctx.lineTo(p.x - r, p.y);
            ctx.closePath();
            ctx.fillStyle = colors.delivery;
            ctx.globalAlpha = selected ? 1 : 0.45;
            ctx.fill();
            ctx.globalAlpha = 1;
            ctx.lineWidth = 2;
            ctx.strokeStyle = 'rgba(0,0,0,0.5)';
            ctx.stroke();

            if (selected) drawLabel(dp.label, p);
        });
    }

    // Zoom with the mouse wheel (around the cursor), pan with left click and drag.
    let isPanning = false;
    let panStart = null;

    canvas.addEventListener('wheel', (e) => {
        e.preventDefault();
        const rect = canvas.getBoundingClientRect();
        const mouseX = e.clientX - rect.left;
        const mouseY = e.clientY - rect.top;
        const factor = e.deltaY < 0 ? 1.15 : 1 / 1.15;
        zoomAt(mouseX, mouseY, rect.width, rect.height, factor);
        renderMap();
    }, { passive: false });

    canvas.addEventListener('mousedown', (e) => {
        if (e.button !== 0) return;
        isPanning = true;
        panStart = { x: e.clientX, y: e.clientY, offsetX: view.offsetX, offsetY: view.offsetY };
        canvas.classList.add('trp-panning');
    });

    window.addEventListener('mousemove', (e) => {
        if (!isPanning) return;
        const rect = canvas.getBoundingClientRect();
        view.offsetX = panStart.offsetX + (e.clientX - panStart.x);
        view.offsetY = panStart.offsetY + (e.clientY - panStart.y);
        clampView(rect.width, rect.height);
        renderMap();
    });

    window.addEventListener('mouseup', () => {
        if (!isPanning) return;
        isPanning = false;
        canvas.classList.remove('trp-panning');
    });

    canvas.addEventListener('dblclick', () => {
        view.scale = 1;
        view.offsetX = 0;
        view.offsetY = 0;
        renderMap();
    });

    function openMenu(stationsPayload, levelsPayload, deliveryPayload) {
        stations = stationsPayload || [];
        levels = levelsPayload || [];
        deliveryPoints = deliveryPayload || [];
        selectedOrder = [];
        // The first point is chosen in advance: without one the route cannot be confirmed.
        selectedDeliveryId = deliveryPoints.length > 0 ? deliveryPoints[0].id : null;
        testModeToggle.checked = false;
        view.scale = 1;
        view.offsetX = 0;
        view.offsetY = 0;
        renderStationList();
        renderDeliveryList();
        updateFooter();

        // Show first, THEN render the map: rendered while #app was hidden (display: none),
        // getBoundingClientRect() returned 0x0 and the canvas stayed empty until the next click.
        app.classList.remove('hidden');
        requestAnimationFrame(renderMap);
        if (!releaseEsc) releaseEsc = TEUI.esc(cancel);
    }

    let releaseEsc = null;

    function closeMenu() {
        app.classList.add('hidden');
        if (releaseEsc) {
            releaseEsc();
            releaseEsc = null;
        }
    }

    function cancel() {
        post('transport:close');
        closeMenu();
    }

    testModeToggle.addEventListener('change', updateFooter);

    closeBtn.addEventListener('click', cancel);

    confirmBtn.addEventListener('click', () => {
        if (confirmBtn.disabled) return;
        post('transport:confirmRoute', {
            stationIds: selectedOrder,
            deliveryPointId: selectedDeliveryId,
            testMode: testModeToggle.checked,
        });
        closeMenu();
    });

    // Texts come from the locale files of the resource (client/nui.lua), one per data-text key; ui_locale is the
    // language tag the number format falls back to when the theme sets none.
    function applyTexts(t) {
        texts = t || {};
        document.querySelectorAll('[data-text]').forEach((el) => {
            const value = texts[el.dataset.text];
            if (typeof value === 'string') el.textContent = value;
        });
        document.querySelectorAll('[data-text-aria]').forEach((el) => {
            const value = texts[el.dataset.textAria];
            if (typeof value === 'string') el.setAttribute('aria-label', value);
        });
        if (typeof texts.ui_locale === 'string') document.documentElement.lang = texts.ui_locale;
    }

    TEIcons.mount();
    TEUI.listen();

    window.addEventListener('message', (event) => {
        const data = event.data;
        if (!data || !data.action) return;

        if (data.action === 'te:theme') {
            // TEUI.listen() has applied it; money and the canvas colours follow the new theme.
            if (!app.classList.contains('hidden')) {
                renderStationList();
                updateFooter();
                renderMap();
            }
        } else if (data.action === 'open') {
            applyTexts(data.texts || {});
            setMap(data.map);
            openMenu(data.stations, data.levels, data.deliveryPoints);
        } else if (data.action === 'close') {
            closeMenu();
        }
    });

    TEUI.ready();
})();
