(function (global) {
  const T = global.Tablet, st = T.st, esc = T.esc, ic = T.ic;
  const APP = 'games';
  const W = 720, H = 480;
  const GAMES = [
    { id: 'snake', icon: 'feather' },
    { id: 'pairs', icon: 'grid' },
    { id: 'bricks', icon: 'play' },
    { id: 'code', icon: 'lock' },
    { id: 'mines', icon: 'flag' },
    { id: 'echo', icon: 'repeat' },
    { id: 'slide', icon: 'transfer' },
    { id: 'aim', icon: 'sun' },
    { id: 'dodge', icon: 'up' },
    { id: 'four', icon: 'coin' },
  ];
  const gt = (g, field) => T.t(`ui_games_${g.id}_${field}`);
  const G = { game: 'snake', run: null, scores: null, loading: false };

  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const round = (ctx, x, y, w, h, r) => {
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + h, r);
    ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r);
    ctx.arcTo(x, y, x + w, y, r);
    ctx.closePath();
    ctx.fill();
  };

  const engines = {
    snake(ctx, api) {
      const C = 30, cols = W / C, rows = H / C;
      const MOVES = { ArrowUp: [0, -1], w: [0, -1], ArrowDown: [0, 1], s: [0, 1], ArrowLeft: [-1, 0], a: [-1, 0], ArrowRight: [1, 0], d: [1, 0] };
      let dir = [1, 0], next = [1, 0], body = [[6, 8], [5, 8], [4, 8]], food = [14, 8], score = 0, acc = 0, step = 125, dead = false;
      const place = () => {
        do { food = [Math.floor(Math.random() * cols), Math.floor(Math.random() * rows)]; }
        while (body.some((b) => b[0] === food[0] && b[1] === food[1]));
      };
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        ctx.fillStyle = 'rgba(255,255,255,.035)';
        for (let x = 0; x < cols; x += 1) for (let y = x % 2; y < rows; y += 2) ctx.fillRect(x * C, y * C, C, C);
        ctx.fillStyle = '#ff5a4d';
        ctx.beginPath();
        ctx.arc(food[0] * C + C / 2, food[1] * C + C / 2, C * 0.34, 0, Math.PI * 2);
        ctx.fill();
        body.forEach((b, i) => { ctx.fillStyle = i ? '#00b600' : '#6dff6d'; round(ctx, b[0] * C + 2, b[1] * C + 2, C - 4, C - 4, 8); });
      };
      return {
        frame(dt) {
          if (dead) return;
          acc += dt;
          while (acc >= step) {
            acc -= step;
            dir = next;
            const head = [body[0][0] + dir[0], body[0][1] + dir[1]];
            if (head[0] < 0 || head[1] < 0 || head[0] >= cols || head[1] >= rows || body.some((b) => b[0] === head[0] && b[1] === head[1])) { dead = true; draw(); api.end(score); return; }
            body.unshift(head);
            if (head[0] === food[0] && head[1] === food[1]) { score += 10; api.score(score); step = Math.max(62, step - 2); place(); } else body.pop();
          }
          draw();
        },
        key(k, down) {
          const v = MOVES[k];
          if (!v) return false;
          if (down && (v[0] !== -dir[0] || v[1] !== -dir[1])) next = v;
          return true;
        },
      };
    },

    pairs(ctx, api) {
      const SYMBOLS = ['🚗', '🏠', '💼', '🔧', '🌴', '🎰', '🚁', '⛽', '🍔', '💎', '🎧', '🚓'];
      const cols = 6, rows = 4, pad = 12, cw = (W - pad * (cols + 1)) / cols, ch = (H - pad * (rows + 1)) / rows;
      const deck = SYMBOLS.concat(SYMBOLS).map((s) => ({ s, open: false, done: false }));
      for (let i = deck.length - 1; i > 0; i -= 1) { const j = Math.floor(Math.random() * (i + 1)); const t = deck[i]; deck[i] = deck[j]; deck[j] = t; }
      let first = null, lock = 0, moves = 0, time = 0, found = 0, over = false;
      const rect = (i) => [pad + (i % cols) * (cw + pad), pad + Math.floor(i / cols) * (ch + pad)];
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        deck.forEach((c, i) => {
          const r = rect(i);
          ctx.fillStyle = c.done ? '#123018' : c.open ? '#f4f6f4' : '#1d2a21';
          round(ctx, r[0], r[1], cw, ch, 12);
          if (c.open || c.done) {
            ctx.font = '46px "Segoe UI Emoji","Apple Color Emoji",sans-serif';
            ctx.globalAlpha = c.done ? 0.55 : 1;
            ctx.fillStyle = '#111';
            ctx.fillText(c.s, r[0] + cw / 2, r[1] + ch / 2 + 3);
            ctx.globalAlpha = 1;
          } else {
            ctx.fillStyle = '#00b600';
            ctx.beginPath();
            ctx.arc(r[0] + cw / 2, r[1] + ch / 2, 9, 0, Math.PI * 2);
            ctx.fill();
          }
        });
      };
      return {
        frame(dt) {
          if (!over) time += dt;
          if (lock) {
            lock -= dt;
            if (lock <= 0) { lock = 0; deck.forEach((c) => { if (!c.done) c.open = false; }); first = null; }
          }
          draw();
        },
        click(x, y) {
          if (lock || over) return;
          const c = deck.find((card, i) => { const r = rect(i); return x >= r[0] && x <= r[0] + cw && y >= r[1] && y <= r[1] + ch; });
          if (!c || c.open || c.done) return;
          c.open = true;
          if (!first) { first = c; return; }
          moves += 1;
          if (first.s === c.s) {
            first.done = true;
            c.done = true;
            first = null;
            found += 1;
            api.score(found * 100);
            if (found === SYMBOLS.length) { over = true; draw(); api.end(Math.max(100, Math.round(2400 - moves * 40 - (time / 1000) * 4))); }
          } else lock = 750;
        },
      };
    },

    bricks(ctx, api) {
      const cols = 10, rows = 5, bw = 62, bh = 22, gap = 6, left = (W - (cols * bw + (cols - 1) * gap)) / 2, top = 54, pw = 112, R = 8;
      const COLORS = ['#ff5a4d', '#ff9f43', '#ffd24d', '#6dff6d', '#4db8ff'];
      let bricks = [], px = W / 2, ball = { x: W / 2, y: H - 46, vx: 0, vy: 0 }, lives = 3, score = 0, level = 1, dead = false, held = 0, stuck = true;
      const build = () => {
        bricks = [];
        for (let r = 0; r < rows; r += 1) for (let c = 0; c < cols; c += 1) bricks.push({ x: left + c * (bw + gap), y: top + r * (bh + gap), color: COLORS[r], on: true });
      };
      const launch = () => {
        if (!stuck || dead) return;
        stuck = false;
        const speed = 0.36 + level * 0.03, angle = -0.6 + Math.random() * 1.2;
        ball.vx = speed * Math.sin(angle);
        ball.vy = -speed * Math.cos(angle);
      };
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        bricks.forEach((b) => { if (b.on) { ctx.fillStyle = b.color; round(ctx, b.x, b.y, bw, bh, 5); } });
        ctx.fillStyle = '#f4f6f4';
        round(ctx, px - pw / 2, H - 30, pw, 12, 6);
        ctx.fillStyle = '#6dff6d';
        ctx.beginPath();
        ctx.arc(ball.x, ball.y, R, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = 'rgba(255,255,255,.7)';
        ctx.font = '600 15px "Segoe UI",Arial,sans-serif';
        ctx.textBaseline = 'top';
        ctx.textAlign = 'left';
        ctx.fillText(T.t('ui_games_balls', { n: lives }), 16, 14);
        ctx.textAlign = 'right';
        ctx.fillText(T.t('ui_games_round', { n: level }), W - 16, 14);
        if (stuck) { ctx.textAlign = 'center'; ctx.fillText(T.t('ui_games_bricks_launch'), W / 2, H - 78); }
      };
      build();
      return {
        frame(dt) {
          if (dead) return;
          if (held) px = clamp(px + held * 0.62 * dt, pw / 2, W - pw / 2);
          if (stuck) {
            ball.x = px;
            ball.y = H - 39;
          } else {
            const steps = 2, part = dt / steps;
            for (let n = 0; n < steps && !dead && !stuck; n += 1) {
              ball.x += ball.vx * part;
              ball.y += ball.vy * part;
              if (ball.x < R) { ball.x = R; ball.vx = Math.abs(ball.vx); }
              if (ball.x > W - R) { ball.x = W - R; ball.vx = -Math.abs(ball.vx); }
              if (ball.y < R) { ball.y = R; ball.vy = Math.abs(ball.vy); }
              if (ball.vy > 0 && ball.y >= H - 30 - R && ball.y <= H - 14 && Math.abs(ball.x - px) <= pw / 2 + R) {
                const speed = Math.hypot(ball.vx, ball.vy), angle = ((ball.x - px) / (pw / 2)) * 1.05;
                ball.vx = speed * Math.sin(angle);
                ball.vy = -speed * Math.cos(angle);
                ball.y = H - 31 - R;
              }
              const hit = bricks.find((b) => b.on && ball.x > b.x - R && ball.x < b.x + bw + R && ball.y > b.y - R && ball.y < b.y + bh + R);
              if (hit) {
                hit.on = false;
                score += 10;
                api.score(score);
                if (ball.x < hit.x || ball.x > hit.x + bw) ball.vx = -ball.vx; else ball.vy = -ball.vy;
                if (!bricks.some((b) => b.on)) { level += 1; build(); stuck = true; }
              }
              if (ball.y > H + 20) {
                lives -= 1;
                if (lives <= 0) { dead = true; draw(); api.end(score); return; }
                stuck = true;
              }
            }
          }
          draw();
        },
        key(k, down) {
          if (k === 'ArrowLeft' || k === 'a') { held = down ? -1 : (held === -1 ? 0 : held); return true; }
          if (k === 'ArrowRight' || k === 'd') { held = down ? 1 : (held === 1 ? 0 : held); return true; }
          if (k === ' ' || k === 'ArrowUp' || k === 'w') { if (down) launch(); return true; }
          return false;
        },
        move(x) { px = clamp(x, pw / 2, W - pw / 2); },
        click() { launch(); },
      };
    },

    code(ctx, api) {
      const COLORS = ['#ff5a4d', '#ff9f43', '#ffd24d', '#6dff6d', '#4db8ff', '#c77dff'];
      const SLOTS = 4, TRIES = 10;
      const secret = Array.from({ length: SLOTS }, () => Math.floor(Math.random() * COLORS.length));
      const rows = [];
      let cur = [], over = false;
      const rowY = (i) => 36 + i * 43, pegX = (i) => 86 + i * 48;
      const pal = (i) => [476 + (i % 3) * 84, 96 + Math.floor(i / 3) * 84];
      const CHECK = [436, 232, 248, 46], BACK = [436, 288, 248, 40];
      const inside = (x, y, r) => x >= r[0] && x <= r[0] + r[2] && y >= r[1] && y <= r[1] + r[3];
      const judge = (guess) => {
        let exact = 0;
        const a = [], b = [];
        guess.forEach((v, i) => { if (v === secret[i]) exact += 1; else { a.push(v); b.push(secret[i]); } });
        let near = 0;
        a.forEach((v) => { const at = b.indexOf(v); if (at >= 0) { near += 1; b.splice(at, 1); } });
        return [exact, near];
      };
      const dot = (x, y, r, color, hollow) => {
        ctx.beginPath();
        ctx.arc(x, y, r, 0, Math.PI * 2);
        if (hollow) { ctx.lineWidth = 2; ctx.strokeStyle = color; ctx.stroke(); } else { ctx.fillStyle = color; ctx.fill(); }
      };
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        ctx.textBaseline = 'middle';
        for (let i = 0; i < TRIES; i += 1) {
          const y = rowY(i), done = rows[i], active = i === rows.length && !over;
          ctx.fillStyle = active ? 'rgba(0,182,0,.16)' : 'rgba(255,255,255,.035)';
          round(ctx, 22, y - 19, 384, 38, 10);
          ctx.fillStyle = 'rgba(255,255,255,.45)';
          ctx.font = '600 13px "Segoe UI",Arial,sans-serif';
          ctx.textAlign = 'center';
          ctx.fillText(String(i + 1), 44, y);
          const guess = done ? done.guess : active ? cur : [];
          for (let s = 0; s < SLOTS; s += 1) {
            if (guess[s] === undefined) dot(pegX(s), y, 13, 'rgba(255,255,255,.22)', true);
            else dot(pegX(s), y, 14, COLORS[guess[s]]);
          }
          if (done) {
            dot(292, y, 7, '#f4f6f4');
            dot(346, y, 6, '#f4f6f4', true);
            ctx.fillStyle = '#f4f6f4';
            ctx.font = '700 16px "Segoe UI",Arial,sans-serif';
            ctx.textAlign = 'left';
            ctx.fillText(String(done.res[0]), 305, y + 1);
            ctx.fillText(String(done.res[1]), 359, y + 1);
          }
        }
        COLORS.forEach((c, i) => { const p = pal(i); dot(p[0], p[1], 30, c); });
        ctx.font = '700 15px "Segoe UI",Arial,sans-serif';
        ctx.textAlign = 'center';
        ctx.fillStyle = cur.length === SLOTS && !over ? '#00b600' : 'rgba(255,255,255,.1)';
        round(ctx, CHECK[0], CHECK[1], CHECK[2], CHECK[3], 23);
        ctx.fillStyle = cur.length === SLOTS && !over ? '#031003' : 'rgba(255,255,255,.4)';
        ctx.fillText(T.t('ui_games_code_check'), CHECK[0] + CHECK[2] / 2, CHECK[1] + CHECK[3] / 2 + 1);
        ctx.fillStyle = 'rgba(255,255,255,.07)';
        round(ctx, BACK[0], BACK[1], BACK[2], BACK[3], 20);
        ctx.fillStyle = 'rgba(255,255,255,.75)';
        ctx.fillText(T.t('ui_games_code_undo'), BACK[0] + BACK[2] / 2, BACK[1] + BACK[3] / 2 + 1);
        ctx.textAlign = 'left';
        ctx.font = '13px "Segoe UI",Arial,sans-serif';
        ctx.fillStyle = 'rgba(255,255,255,.62)';
        dot(446, 362, 7, '#f4f6f4');
        ctx.fillText(T.t('ui_games_code_exact'), 462, 363);
        dot(446, 388, 6, '#f4f6f4', true);
        ctx.fillStyle = 'rgba(255,255,255,.62)';
        ctx.fillText(T.t('ui_games_code_near'), 462, 389);
        ctx.fillText(T.t('ui_games_code_repeat'), 438, 418);
        ctx.fillText(T.t('ui_games_code_try', { n: Math.min(rows.length + 1, TRIES), total: TRIES }), 438, 444);
      };
      const finish = (won) => {
        over = true;
        draw();
        const pegs = secret.map((v) => `<i style="background:${COLORS[v]}"></i>`).join('');
        api.end(won ? 1100 - rows.length * 100 : 0, T.t(won ? 'ui_games_code_won' : 'ui_games_code_lost'), `<div class="gm-code">${T.t('ui_games_code_was', { code: pegs })}</div>`);
      };
      const check = () => {
        if (over || cur.length !== SLOTS) return;
        const res = judge(cur);
        rows.push({ guess: cur, res });
        cur = [];
        if (res[0] === SLOTS) finish(true);
        else if (rows.length >= TRIES) finish(false);
      };
      return {
        frame() { if (!over) draw(); },
        click(x, y) {
          if (over) return;
          const hit = COLORS.findIndex((c, i) => { const p = pal(i); return Math.hypot(x - p[0], y - p[1]) <= 31; });
          if (hit >= 0) { if (cur.length < SLOTS) cur.push(hit); return; }
          if (inside(x, y, CHECK)) { check(); return; }
          if (inside(x, y, BACK)) { cur.pop(); return; }
          const yy = rowY(rows.length);
          for (let s = 0; s < cur.length; s += 1) if (Math.hypot(x - pegX(s), y - yy) <= 16) { cur.splice(s, 1); return; }
        },
        key(k, down) {
          if (k === 'Enter') { if (down) check(); return true; }
          if (k === 'Backspace') { if (down) cur.pop(); return true; }
          const n = Number(k);
          if (n >= 1 && n <= COLORS.length) { if (down && cur.length < SLOTS && !over) cur.push(n - 1); return true; }
          return false;
        },
      };
    },

    mines(ctx, api) {
      const C = 40, cols = W / C, rows = H / C, MINES = 34;
      const NUM = ['', '#4db8ff', '#6dff6d', '#ff5a4d', '#c77dff', '#ff9f43', '#4de1d2', '#f4f6f4', '#aab4ac'];
      const cells = Array.from({ length: cols * rows }, () => ({ mine: false, open: false, flag: false, n: 0 }));
      let placed = false, over = false, lost = false, opened = 0, time = 0, boom = -1;
      const around = (i) => {
        const x = i % cols, y = Math.floor(i / cols), out = [];
        for (let dy = -1; dy <= 1; dy += 1) for (let dx = -1; dx <= 1; dx += 1) {
          const nx = x + dx, ny = y + dy;
          if ((dx || dy) && nx >= 0 && ny >= 0 && nx < cols && ny < rows) out.push(ny * cols + nx);
        }
        return out;
      };
      const place = (safe) => {
        const keep = around(safe).concat(safe);
        let left = MINES;
        while (left) {
          const i = Math.floor(Math.random() * cells.length);
          if (cells[i].mine || keep.includes(i)) continue;
          cells[i].mine = true;
          left -= 1;
        }
        cells.forEach((c, i) => { c.n = around(i).filter((j) => cells[j].mine).length; });
        placed = true;
      };
      const reveal = (start) => {
        const stack = [start];
        while (stack.length) {
          const i = stack.pop(), c = cells[i];
          if (c.open || c.flag) continue;
          c.open = true;
          opened += 1;
          if (!c.n) around(i).forEach((j) => { if (!cells[j].open) stack.push(j); });
        }
      };
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.font = '700 19px "Segoe UI",Arial,sans-serif';
        cells.forEach((c, i) => {
          const x = (i % cols) * C, y = Math.floor(i / cols) * C;
          ctx.fillStyle = i === boom ? '#8a1f18' : c.open ? '#111a14' : '#223126';
          round(ctx, x + 2, y + 2, C - 4, C - 4, 7);
          if (c.open && c.n) { ctx.fillStyle = NUM[c.n]; ctx.fillText(String(c.n), x + C / 2, y + C / 2 + 1); }
          if (c.flag && !c.open) {
            ctx.globalAlpha = lost && !c.mine ? 0.35 : 1;
            ctx.fillStyle = '#f4f6f4';
            ctx.fillRect(x + 14, y + 10, 2.5, 21);
            ctx.fillStyle = '#ff5a4d';
            ctx.beginPath();
            ctx.moveTo(x + 16.5, y + 10);
            ctx.lineTo(x + 29, y + 16);
            ctx.lineTo(x + 16.5, y + 22);
            ctx.closePath();
            ctx.fill();
            ctx.globalAlpha = 1;
          } else if (lost && c.mine) {
            ctx.fillStyle = i === boom ? '#fff' : '#ff5a4d';
            ctx.beginPath();
            ctx.arc(x + C / 2, y + C / 2, 8, 0, Math.PI * 2);
            ctx.fill();
          }
        });
      };
      const minesLeft = () => {
        const n = MINES - cells.filter((c) => c.flag && !c.open).length;
        api.stat(T.t('ui_games_mines_left'), n, n < 0);
      };
      minesLeft();
      const finish = (hit) => {
        over = true;
        lost = hit >= 0;
        boom = hit;
        if (!lost) { cells.forEach((c) => { if (c.mine) c.flag = true; }); minesLeft(); }
        draw();
        if (lost) api.end(opened * 2, T.t('ui_games_mines_boom'));
        else api.end(1000 + Math.max(0, Math.round(1500 - (time / 1000) * 5)), T.t('ui_games_mines_cleared'));
      };
      return {
        frame(dt) {
          if (over) return;
          if (placed) time += dt;
          draw();
        },
        click(x, y, button) {
          if (over) return;
          const cx = Math.floor(x / C), cy = Math.floor(y / C);
          if (cx < 0 || cy < 0 || cx >= cols || cy >= rows) return;
          const i = cy * cols + cx, c = cells[i];
          if (button === 2) { if (!c.open) { c.flag = !c.flag; minesLeft(); } return; }
          if (button || c.flag) return;
          if (!placed) place(i);
          let targets = [i];
          if (c.open) {
            if (!c.n || around(i).filter((j) => cells[j].flag).length !== c.n) return;
            targets = around(i).filter((j) => !cells[j].flag && !cells[j].open);
          }
          const bad = targets.find((j) => cells[j].mine);
          if (bad !== undefined) { finish(bad); return; }
          targets.forEach(reveal);
          api.score(opened * 2);
          if (opened === cells.length - MINES) finish(-1);
        },
      };
    },

    echo(ctx, api) {
      const COLORS = ['#ff5a4d', '#ff9f43', '#ffd24d', '#6dff6d', '#4de1d2', '#4db8ff', '#7a8cff', '#c77dff', '#ff7ac8'];
      const S = 132, gap = 14, left = (W - S * 3 - gap * 2) / 2, top = (H - S * 3 - gap * 2) / 2;
      const seq = [Math.floor(Math.random() * 9)];
      let phase = 'wait', clock = 700, at = 0, lit = -1, glow = 0, pos = 0, over = false, wrong = -1;
      const rect = (i) => [left + (i % 3) * (S + gap), top + Math.floor(i / 3) * (S + gap)];
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        COLORS.forEach((c, i) => {
          const r = rect(i);
          ctx.globalAlpha = i === lit ? 1 : 0.2;
          ctx.fillStyle = c;
          round(ctx, r[0], r[1], S, S, 18);
          ctx.globalAlpha = 1;
          if (i === wrong) { ctx.lineWidth = 4; ctx.strokeStyle = '#f4f6f4'; ctx.stroke(); }
        });
        ctx.fillStyle = 'rgba(255,255,255,.7)';
        ctx.font = '600 15px "Segoe UI",Arial,sans-serif';
        ctx.textAlign = 'left';
        ctx.textBaseline = 'top';
        ctx.fillText(T.t(over ? 'ui_games_echo_over' : phase === 'input' ? 'ui_games_your_turn' : 'ui_games_echo_watch'), 18, 16);
        ctx.fillStyle = 'rgba(255,255,255,.45)';
        ctx.fillText(T.t('ui_games_round', { n: seq.length }), 18, 40);
      };
      return {
        frame(dt) {
          if (over) return;
          if (phase === 'show') {
            clock -= dt;
            if (clock <= 0) {
              if (lit >= 0) { lit = -1; clock = 150; }
              else if (at < seq.length) { lit = seq[at]; at += 1; clock = Math.max(230, 480 - seq.length * 14); }
              else { phase = 'input'; pos = 0; }
            }
          } else {
            if (glow > 0) { glow -= dt; if (glow <= 0) lit = -1; }
            if (phase === 'wait') {
              clock -= dt;
              if (clock <= 0) { phase = 'show'; at = 0; lit = -1; glow = 0; clock = 0; }
            }
          }
          draw();
        },
        click(x, y) {
          if (over || phase !== 'input') return;
          const hit = COLORS.findIndex((c, i) => { const r = rect(i); return x >= r[0] && x <= r[0] + S && y >= r[1] && y <= r[1] + S; });
          if (hit < 0) return;
          lit = hit;
          glow = 200;
          if (hit !== seq[pos]) {
            over = true;
            wrong = hit;
            lit = seq[pos];
            draw();
            api.end((seq.length - 1) * 10, T.t('ui_games_echo_wrong'));
            return;
          }
          pos += 1;
          if (pos === seq.length) {
            api.score(seq.length * 10);
            seq.push(Math.floor(Math.random() * 9));
            phase = 'wait';
            clock = 750;
          }
        },
      };
    },

    slide(ctx, api) {
      const N = 4, S = 104, gap = 8, left = (W - N * S - (N - 1) * gap) / 2, top = (H - N * S - (N - 1) * gap) / 2;
      const tiles = Array.from({ length: N * N }, (v, i) => (i + 1) % (N * N));
      let hole = N * N - 1, moves = 0, time = 0, over = false, shown = -1;
      const swap = (i) => { tiles[hole] = tiles[i]; tiles[i] = 0; hole = i; };
      const near = (i) => {
        const x = i % N, y = Math.floor(i / N), out = [];
        if (x) out.push(i - 1);
        if (x < N - 1) out.push(i + 1);
        if (y) out.push(i - N);
        if (y < N - 1) out.push(i + N);
        return out;
      };
      const solved = () => tiles.every((v, i) => v === (i + 1) % (N * N));
      let prev = -1;
      for (let n = 0; n < 240; n += 1) {
        const opts = near(hole).filter((i) => i !== prev);
        prev = hole;
        swap(opts[Math.floor(Math.random() * opts.length)]);
      }
      if (solved()) swap(near(hole)[0]);
      const worth = () => Math.max(100, Math.round(3000 - moves * 6 - (time / 1000) * 3));
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.font = '800 36px "Segoe UI",Arial,sans-serif';
        tiles.forEach((v, i) => {
          const x = left + (i % N) * (S + gap), y = top + Math.floor(i / N) * (S + gap);
          if (!v) { ctx.fillStyle = 'rgba(255,255,255,.03)'; round(ctx, x, y, S, S, 14); return; }
          const home = v === i + 1;
          ctx.fillStyle = home ? '#123a1b' : '#1d2a21';
          round(ctx, x, y, S, S, 14);
          ctx.fillStyle = home ? '#6dff6d' : '#f4f6f4';
          ctx.fillText(String(v), x + S / 2, y + S / 2 + 2);
        });
        const sec = Math.floor(time / 1000);
        ctx.font = '600 15px "Segoe UI",Arial,sans-serif';
        ctx.textAlign = 'left';
        ctx.textBaseline = 'top';
        ctx.fillStyle = 'rgba(255,255,255,.7)';
        ctx.fillText(T.t('ui_games_moves', { n: moves }), 18, 16);
        ctx.fillStyle = 'rgba(255,255,255,.45)';
        ctx.fillText(T.t('ui_games_time', { time: `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}` }), 18, 40);
      };
      const push = (i) => {
        if (over || i === hole || i < 0 || i >= N * N) return;
        const x = i % N, y = Math.floor(i / N), hx = hole % N, hy = Math.floor(hole / N);
        if (x !== hx && y !== hy) return;
        const step = x === hx ? (y < hy ? -N : N) : (x < hx ? -1 : 1);
        while (hole !== i) { swap(hole + step); moves += 1; }
        if (solved()) { over = true; draw(); api.end(worth(), T.t('ui_games_slide_solved')); }
      };
      return {
        frame(dt) {
          if (over) return;
          if (moves) time += dt;
          const w = worth();
          if (w !== shown) { shown = w; api.score(w); }
          draw();
        },
        click(x, y) {
          const cx = Math.floor((x - left) / (S + gap)), cy = Math.floor((y - top) / (S + gap));
          if (cx < 0 || cy < 0 || cx >= N || cy >= N) return;
          push(cy * N + cx);
        },
        key(k, down) {
          const hx = hole % N, hy = Math.floor(hole / N);
          let target = null;
          if (k === 'ArrowUp' || k === 'w') target = hy < N - 1 ? hole + N : -1;
          else if (k === 'ArrowDown' || k === 's') target = hy > 0 ? hole - N : -1;
          else if (k === 'ArrowLeft' || k === 'a') target = hx < N - 1 ? hole + 1 : -1;
          else if (k === 'ArrowRight' || k === 'd') target = hx > 0 ? hole - 1 : -1;
          if (target === null) return false;
          if (down) push(target);
          return true;
        },
      };
    },

    aim(ctx, api) {
      const TOTAL = 30000, R = 30;
      let left = TOTAL, score = 0, hits = 0, flash = 0, over = false, t = null;
      const spawn = () => {
        t = { x: R + 20 + Math.random() * (W - 2 * R - 40), y: 64 + R + Math.random() * (H - 2 * R - 84), age: 0, life: Math.max(620, 1250 - hits * 14) };
      };
      const size = () => R * (1 - 0.45 * (t.age / t.life));
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        if (flash > 0) { ctx.fillStyle = `rgba(255,90,77,${(flash / 140) * 0.22})`; ctx.fillRect(0, 0, W, H); }
        ctx.fillStyle = 'rgba(255,255,255,.08)';
        round(ctx, 20, 18, W - 40, 8, 4);
        ctx.fillStyle = left < 6000 ? '#ff9f43' : '#00b600';
        round(ctx, 20, 18, Math.max(8, (W - 40) * (left / TOTAL)), 8, 4);
        ctx.fillStyle = 'rgba(255,255,255,.6)';
        ctx.font = '600 14px "Segoe UI",Arial,sans-serif';
        ctx.textAlign = 'left';
        ctx.textBaseline = 'top';
        ctx.fillText(T.t('ui_games_hits_label', { n: hits }), 20, 36);
        ctx.textAlign = 'right';
        ctx.fillText(`${Math.max(0, Math.ceil(left / 1000))} s`, W - 20, 36);
        if (over) return;
        const r = size();
        [[1, '#6dff6d'], [0.68, '#0c120e'], [0.36, '#6dff6d']].forEach((ring) => {
          ctx.fillStyle = ring[1];
          ctx.beginPath();
          ctx.arc(t.x, t.y, r * ring[0], 0, Math.PI * 2);
          ctx.fill();
        });
      };
      spawn();
      return {
        frame(dt) {
          if (over) return;
          left -= dt;
          if (left <= 0) {
            over = true;
            draw();
            api.end(score, T.t('ui_games_aim_timeup'), `<div class="gm-code">${esc(T.t(hits === 1 ? 'ui_games_hits_one' : 'ui_games_hits_other', { n: hits }))}</div>`);
            return;
          }
          t.age += dt;
          if (t.age >= t.life) spawn();
          if (flash > 0) flash -= dt;
          draw();
        },
        click(x, y) {
          if (over) return;
          if (Math.hypot(x - t.x, y - t.y) <= size() + 3) {
            hits += 1;
            score += 40 + Math.round(60 * (1 - t.age / t.life));
            spawn();
          } else {
            score = Math.max(0, score - 25);
            flash = 140;
          }
          api.score(score);
        },
      };
    },

    dodge(ctx, api) {
      const SHIP_Y = H - 46, SHIP_R = 13;
      const stars = Array.from({ length: 70 }, () => [Math.random() * W, Math.random() * H, Math.random() * 1.4 + 0.4]);
      let rocks = [], px = W / 2, held = 0, time = 0, next = 500, dead = false, shown = -1;
      const draw = () => {
        ctx.fillStyle = '#080c10';
        ctx.fillRect(0, 0, W, H);
        ctx.fillStyle = 'rgba(255,255,255,.55)';
        stars.forEach((s) => ctx.fillRect(s[0], (s[1] + time * 0.03 * s[2]) % H, s[2], s[2]));
        rocks.forEach((r) => {
          ctx.fillStyle = '#8d7763';
          ctx.beginPath();
          ctx.arc(r.x, r.y, r.r, 0, Math.PI * 2);
          ctx.fill();
          ctx.fillStyle = '#6a5747';
          ctx.beginPath();
          ctx.arc(r.x - r.r * 0.28, r.y - r.r * 0.2, r.r * 0.3, 0, Math.PI * 2);
          ctx.arc(r.x + r.r * 0.36, r.y + r.r * 0.3, r.r * 0.18, 0, Math.PI * 2);
          ctx.fill();
        });
        ctx.fillStyle = dead ? '#ff5a4d' : '#ff9f43';
        ctx.beginPath();
        ctx.moveTo(px - 6, SHIP_Y + 12);
        ctx.lineTo(px, SHIP_Y + 22 + (dead ? 0 : (time % 120) / 20));
        ctx.lineTo(px + 6, SHIP_Y + 12);
        ctx.closePath();
        ctx.fill();
        ctx.fillStyle = dead ? '#ff5a4d' : '#6dff6d';
        ctx.beginPath();
        ctx.moveTo(px, SHIP_Y - 18);
        ctx.lineTo(px - 14, SHIP_Y + 12);
        ctx.lineTo(px + 14, SHIP_Y + 12);
        ctx.closePath();
        ctx.fill();
      };
      return {
        frame(dt) {
          if (dead) return;
          time += dt;
          if (held) px = clamp(px + held * 0.5 * dt, 16, W - 16);
          next -= dt;
          if (next <= 0) {
            const r = 10 + Math.random() * 18;
            rocks.push({ x: r + Math.random() * (W - 2 * r), y: -r, r, v: (0.16 + Math.random() * 0.12) * (1 + time / 45000), d: (Math.random() - 0.5) * 0.06 });
            next = Math.max(150, 520 - time / 110);
          }
          rocks.forEach((r) => { r.y += r.v * dt; r.x += r.d * dt; });
          rocks = rocks.filter((r) => r.y < H + 40);
          const score = Math.floor(time / 100);
          if (score !== shown) { shown = score; api.score(score); }
          if (rocks.some((r) => Math.hypot(r.x - px, r.y - SHIP_Y) < r.r + SHIP_R - 3)) {
            dead = true;
            draw();
            api.end(score, T.t('ui_games_dodge_hit'));
            return;
          }
          draw();
        },
        key(k, down) {
          if (k === 'ArrowLeft' || k === 'a') { held = down ? -1 : (held === -1 ? 0 : held); return true; }
          if (k === 'ArrowRight' || k === 'd') { held = down ? 1 : (held === 1 ? 0 : held); return true; }
          return false;
        },
        move(x) { px = clamp(x, 16, W - 16); },
      };
    },

    four(ctx, api) {
      const COLS = 7, ROWS = 6, S = 62, left = (W - COLS * S) / 2, top = H - ROWS * S - 18;
      const ORDER = [3, 2, 4, 1, 5, 0, 6], DIRS = [[1, 0], [0, 1], [1, 1], [1, -1]];
      const TINT = ['', '#6dff6d', '#ff9f43'];
      const grid = Array.from({ length: COLS }, () => []);
      let turn = 1, fall = null, think = 0, hover = 3, over = false, won = null, moves = 0;
      const at = (c, r) => (c >= 0 && c < COLS && r >= 0 && r < ROWS && grid[c][r]) || 0;
      const line = (who) => {
        for (let c = 0; c < COLS; c += 1) for (let r = 0; r < grid[c].length; r += 1) {
          if (grid[c][r] !== who) continue;
          for (const d of DIRS) {
            if (at(c + d[0], r + d[1]) === who && at(c + 2 * d[0], r + 2 * d[1]) === who && at(c + 3 * d[0], r + 3 * d[1]) === who) return [0, 1, 2, 3].map((n) => [c + n * d[0], r + n * d[1]]);
          }
        }
        return null;
      };
      const rate = () => {
        let v = 0;
        for (let c = 0; c < COLS; c += 1) for (let r = 0; r < ROWS; r += 1) for (const d of DIRS) {
          const ec = c + 3 * d[0], er = r + 3 * d[1];
          if (ec >= COLS || er >= ROWS || er < 0) continue;
          let mine = 0, theirs = 0;
          for (let n = 0; n < 4; n += 1) { const w = at(c + n * d[0], r + n * d[1]); if (w === 2) mine += 1; else if (w === 1) theirs += 1; }
          if (!theirs) v += [0, 1, 5, 24, 0][mine]; else if (!mine) v -= [0, 1, 5, 28, 0][theirs];
        }
        return v + grid[3].filter((w) => w === 2).length * 3;
      };
      const search = (depth, alpha, beta, ai) => {
        if (line(ai ? 1 : 2)) return ai ? -100000 - depth : 100000 + depth;
        const free = ORDER.filter((c) => grid[c].length < ROWS);
        if (!free.length) return 0;
        if (!depth) return rate();
        let best = ai ? -Infinity : Infinity;
        for (const c of free) {
          grid[c].push(ai ? 2 : 1);
          const v = search(depth - 1, alpha, beta, !ai);
          grid[c].pop();
          if (ai) { best = Math.max(best, v); alpha = Math.max(alpha, best); } else { best = Math.min(best, v); beta = Math.min(beta, best); }
          if (alpha >= beta) break;
        }
        return best;
      };
      const choose = () => {
        let best = -Infinity, picks = [];
        ORDER.filter((c) => grid[c].length < ROWS).forEach((c) => {
          grid[c].push(2);
          const v = search(3, -Infinity, Infinity, false);
          grid[c].pop();
          if (v > best) { best = v; picks = [c]; } else if (v === best) picks.push(c);
        });
        return picks[Math.floor(Math.random() * picks.length)];
      };
      const cx = (c) => left + c * S + S / 2, cy = (r) => top + (ROWS - 1 - r) * S + S / 2;
      const disc = (x, y, who, mark) => {
        ctx.fillStyle = TINT[who];
        ctx.beginPath();
        ctx.arc(x, y, 24, 0, Math.PI * 2);
        ctx.fill();
        ctx.lineWidth = mark ? 4 : 3;
        ctx.strokeStyle = mark ? '#f4f6f4' : 'rgba(0,0,0,.22)';
        ctx.beginPath();
        ctx.arc(x, y, mark ? 24 : 16, 0, Math.PI * 2);
        ctx.stroke();
      };
      const draw = () => {
        ctx.fillStyle = '#0c120e';
        ctx.fillRect(0, 0, W, H);
        ctx.fillStyle = '#16221a';
        round(ctx, left - 10, top - 10, COLS * S + 20, ROWS * S + 20, 18);
        for (let c = 0; c < COLS; c += 1) for (let r = 0; r < ROWS; r += 1) {
          ctx.fillStyle = '#0c120e';
          ctx.beginPath();
          ctx.arc(cx(c), cy(r), 24, 0, Math.PI * 2);
          ctx.fill();
          const who = at(c, r);
          if (!who || (fall && fall.c === c && fall.r === r)) continue;
          const mark = !!won && won.some((p) => p[0] === c && p[1] === r);
          ctx.globalAlpha = won && !mark ? 0.4 : 1;
          disc(cx(c), cy(r), who, mark);
          ctx.globalAlpha = 1;
        }
        if (fall) disc(cx(fall.c), fall.y, grid[fall.c][fall.r], false);
        else if (!over && turn === 1) { ctx.globalAlpha = 0.55; disc(cx(hover), top - 42, 1, false); ctx.globalAlpha = 1; }
        ctx.font = '600 15px "Segoe UI",Arial,sans-serif';
        ctx.textAlign = 'left';
        ctx.textBaseline = 'top';
        ctx.fillStyle = 'rgba(255,255,255,.7)';
        ctx.fillText(T.t(over ? 'ui_games_game_over' : turn === 1 ? 'ui_games_your_turn' : 'ui_games_four_thinking'), 18, 16);
      };
      const drop = (c, who) => {
        grid[c].push(who);
        fall = { c, r: grid[c].length - 1, y: top - 42 };
      };
      const landed = () => {
        const who = grid[fall.c][fall.r];
        fall = null;
        won = line(who);
        if (won || grid.every((col) => col.length >= ROWS)) {
          over = true;
          draw();
          if (won && who === 1) api.end(Math.max(300, 1100 - moves * 40), T.t('ui_games_four_won'));
          else api.end(won ? 0 : 150, T.t(won ? 'ui_games_four_lost' : 'ui_games_four_draw'));
          return;
        }
        turn = who === 1 ? 2 : 1;
        if (turn === 2) think = 380;
      };
      const play = (c) => {
        if (over || fall || turn !== 1 || c < 0 || c >= COLS || grid[c].length >= ROWS) return;
        moves += 1;
        drop(c, 1);
      };
      return {
        frame(dt) {
          if (over) return;
          if (fall) {
            fall.y += dt * 1.5;
            if (fall.y >= cy(fall.r)) landed();
          } else if (turn === 2) {
            think -= dt;
            if (think <= 0) drop(choose(), 2);
          }
          if (!over) draw();
        },
        move(x) { hover = clamp(Math.floor((x - left) / S), 0, COLS - 1); },
        click(x) { play(Math.floor((x - left) / S)); },
        key(k, down) {
          if (k === 'ArrowLeft' || k === 'a') { if (down) hover = clamp(hover - 1, 0, COLS - 1); return true; }
          if (k === 'ArrowRight' || k === 'd') { if (down) hover = clamp(hover + 1, 0, COLS - 1); return true; }
          if (k === 'Enter' || k === ' ' || k === 'ArrowDown' || k === 's') { if (down) play(hover); return true; }
          return false;
        },
      };
    },
  };

  const current = () => GAMES.find((g) => g.id === G.game) || GAMES[0];
  const entry = (id) => (G.scores && G.scores[id]) || { best: 0, top: [] };

  function paint(el) {
    el.querySelectorAll('[data-best]').forEach((n) => { n.textContent = T.t('ui_games_best', { n: Number(entry(n.dataset.best).best) || 0 }); });
    const box = el.querySelector('[data-board]');
    if (!box) return;
    const top = entry(G.game).top || [];
    box.innerHTML = G.scores
      ? (top.map((r, i) => `<div class="gm-rank ${r.me ? 'is-me' : ''}"><i>${i + 1}</i><span>${esc(r.name || T.t('ui_games_unknown'))}</span><b>${Number(r.score) || 0}</b></div>`).join('') || `<div class="gm-none">${esc(T.t('ui_games_board_empty'))}</div>`)
      : `<div class="gm-none">${esc(T.t('ui_games_loading'))}</div>`;
    const own = el.querySelector('[data-own]');
    if (own) own.textContent = String(Number(entry(G.game).best) || 0);
  }

  function loadScores(el) {
    if (G.loading) return;
    G.loading = true;
    T.rpc(APP, 'scores').then((res) => {
      G.loading = false;
      if (res.ok) G.scores = res.data;
      else if (!G.scores) G.scores = {};
      if (el.isConnected) paint(el);
    });
  }

  function start(el) {
    const canvas = el.querySelector('[data-canvas]'), over = el.querySelector('[data-over]'), scoreEl = el.querySelector('[data-score]'), statEl = el.querySelector('[data-stat]');
    const run = { id: G.game, ended: false };
    over.classList.add('is-off');
    scoreEl.textContent = '0';
    statEl.classList.add('is-off');
    run.eng = engines[G.game](canvas.getContext('2d'), {
      score: (n) => { scoreEl.textContent = String(n); },
      stat: (label, n, warn) => {
        statEl.innerHTML = `${esc(label)} <b>${Number(n)}</b>`;
        statEl.classList.toggle('is-warn', !!warn);
        statEl.classList.remove('is-off');
      },
      end: (n, title, extra) => {
        run.ended = true;
        if (G.run === run) G.run = null;
        scoreEl.textContent = String(n);
        over.innerHTML = `<div class="gm-over__box"><div class="gm-over__t">${esc(title || T.t('ui_games_over'))}</div><div class="gm-over__s">${esc(T.t(Number(n) === 1 ? 'ui_games_points_one' : 'ui_games_points_other', { n: Number(n) }))}</div>${extra || ''}<button class="gm-btn" data-start>${esc(T.t('ui_games_again'))}</button></div>`;
        over.classList.remove('is-off');
        T.rpc(APP, 'submit', { game: run.id, score: n }).then((res) => { if (res.ok) { G.scores = res.data; if (el.isConnected) paint(el); } });
      },
    });
    G.run = run;
    let last = performance.now();
    const loop = (now) => {
      if (run.ended || G.run !== run) return;
      if (!canvas.isConnected) { G.run = null; return; }
      if (st.open && st.app === APP) run.eng.frame(Math.min(50, now - last));
      last = now;
      global.requestAnimationFrame(loop);
    };
    global.requestAnimationFrame(loop);
  }

  T.views[APP] = () => {
    const game = current();
    G.run = null;
    const el = T.h(`<div class="gm">
      <aside class="gm-side"><div class="gm-title">${esc(T.t('ui_games_title'))}</div>
        <div class="gm-list">${GAMES.map((g) => `<button class="gm-pick ${g.id === game.id ? 'is-on' : ''}" data-game="${g.id}"><span class="gm-pick__i">${ic(g.icon)}</span><span class="gm-pick__t"><b>${esc(gt(g, 'name'))}</b><small data-best="${g.id}">${esc(T.t('ui_games_best', { n: 0 }))}</small></span></button>`).join('')}</div>
      </aside>
      <section class="gm-main">
        <div class="gm-head"><div><b>${esc(gt(game, 'name'))}</b><span>${esc(gt(game, 'hint'))}</span></div><div class="gm-nums"><div class="gm-score gm-stat is-off" data-stat></div><div class="gm-score">${esc(T.t('ui_games_points'))} <b data-score>0</b></div></div></div>
        <div class="gm-stage"><canvas width="${W}" height="${H}" data-canvas></canvas>
          <div class="gm-over" data-over><div class="gm-over__box"><div class="gm-over__t">${esc(gt(game, 'name'))}</div><div class="gm-over__s">${esc(gt(game, 'text'))}</div><button class="gm-btn" data-start>${esc(T.t('ui_games_play'))}</button></div></div></div>
      </section>
      <aside class="gm-board"><div class="gm-board__h">${esc(T.t('ui_games_board'))}</div><div data-board></div>
        <div class="gm-own"><span>${esc(T.t('ui_games_own_best'))}</span><b data-own>0</b></div></aside>
    </div>`);

    const canvas = el.querySelector('[data-canvas]');
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#0c120e';
    ctx.fillRect(0, 0, W, H);
    const point = (e) => { const r = canvas.getBoundingClientRect(); return [((e.clientX - r.left) / r.width) * W, ((e.clientY - r.top) / r.height) * H]; };
    canvas.addEventListener('mousemove', (e) => { if (G.run && G.run.eng.move) { const p = point(e); G.run.eng.move(p[0], p[1]); } });
    canvas.addEventListener('mousedown', (e) => { if (G.run && G.run.eng.click) { const p = point(e); G.run.eng.click(p[0], p[1], e.button); } });
    canvas.addEventListener('contextmenu', (e) => e.preventDefault());
    el.addEventListener('click', (e) => {
      const pick = e.target.closest('[data-game]');
      if (pick) { G.game = pick.dataset.game; T.render(); return; }
      if (e.target.closest('[data-start]')) start(el);
    });
    paint(el);
    loadScores(el);
    return el;
  };

  const onKey = (down) => (e) => {
    if (!st.open || st.app !== APP || !G.run || !G.run.eng.key) return;
    const k = e.key.length === 1 ? e.key.toLowerCase() : e.key;
    if (G.run.eng.key(k, down)) e.preventDefault();
  };
  document.addEventListener('keydown', onKey(true));
  document.addEventListener('keyup', onKey(false));
})(window);
