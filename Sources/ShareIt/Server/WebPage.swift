import Foundation

/// The single-page UI served to the phone's browser. No external assets.
enum WebPage {
    static func html(hostName: String) -> String {
        template.replacingOccurrences(of: "{{HOST}}", with: escape(hostName))
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static let template = ##"""
    <!DOCTYPE html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
    <meta name="theme-color" content="#0E1015">
    <meta name="color-scheme" content="dark">
    <link rel="icon" href="/favicon.png" type="image/png">
    <link rel="apple-touch-icon" href="/icon.png">
    <link rel="preload" href="/font/rubik.woff2" as="font" type="font/woff2" crossorigin>
    <title>ShareIt · {{HOST}}</title>
    <style>
      @font-face{font-family:"Rubik";src:url("/font/rubik.woff2") format("woff2");font-weight:300 900;font-style:normal;font-display:swap}
      :root{
        --bg:#0E1015; --surface:#161921; --surface2:#1C2029; --stroke:rgba(255,255,255,.07);
        --text:#ECEEF3; --muted:#8B91A1; --accent:#3DDC97; --accent2:#4C8DFF; --danger:#FF6B6B;
      }
      *{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
      html,body{margin:0;background:var(--bg);color:var(--text);
        font:15px/1.4 "Rubik",system-ui,-apple-system,Roboto,sans-serif;-webkit-font-smoothing:antialiased}
      body{min-height:100vh;padding:max(18px,env(safe-area-inset-top)) 18px calc(28px + env(safe-area-inset-bottom))}
      .wrap{max-width:520px;margin:0 auto}
      header{display:flex;align-items:center;gap:12px;margin:4px 2px 22px}
      .logo{width:42px;height:42px;border-radius:11px;flex:none;box-shadow:0 0 0 1px var(--stroke)}
      .title{flex:1;min-width:0}
      .title h1{font-size:19px;margin:0;font-weight:600;letter-spacing:-.01em}
      .title p{margin:1px 0 0;color:var(--muted);font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
      .pill{display:flex;align-items:center;gap:7px;font-size:12px;color:var(--muted);background:var(--surface);
        border:1px solid var(--stroke);padding:6px 10px;border-radius:999px;transition:color .3s}
      .dot{width:7px;height:7px;border-radius:50%;background:var(--accent);box-shadow:0 0 0 0 rgba(61,220,151,.6);animation:pulse 2s infinite}
      .pill.off .dot{background:var(--danger);animation:none}
      @keyframes pulse{0%{box-shadow:0 0 0 0 rgba(61,220,151,.55)}70%{box-shadow:0 0 0 8px rgba(61,220,151,0)}100%{box-shadow:0 0 0 0 rgba(61,220,151,0)}}

      .drop{position:relative;display:block;border-radius:22px;padding:30px 20px;text-align:center;cursor:pointer;
        background:var(--surface);
        border:1px solid var(--stroke);transition:transform .2s ease,border-color .2s}
      .drop:active{transform:scale(.985)}
      .drop.over{border-color:rgba(61,220,151,.6)}
      .drop input{position:absolute;inset:0;opacity:0;cursor:pointer}
      .bubble{width:58px;height:58px;margin:0 auto 14px;border-radius:18px;display:grid;place-items:center;background:var(--accent)}
      .drop h2{margin:0;font-size:17px;font-weight:600}
      .drop p{margin:6px 0 0;color:var(--muted);font-size:13.5px}

      .section{margin-top:26px}
      .section-head{display:flex;align-items:baseline;justify-content:space-between;margin:0 4px 10px}
      .section-head h3{margin:0;font-size:12px;font-weight:600;letter-spacing:.08em;text-transform:uppercase;color:var(--muted)}
      .section-head span{font-size:12px;color:var(--muted)}
      .list{display:flex;flex-direction:column;gap:8px}
      .row{display:flex;align-items:center;gap:12px;padding:12px;border-radius:16px;background:var(--surface);
        border:1px solid var(--stroke);animation:in .35s cubic-bezier(.2,.8,.2,1) both;text-decoration:none;color:inherit}
      .row.leave{animation:out .25s ease forwards}
      @keyframes in{from{opacity:0;transform:translateY(6px) scale(.98)}to{opacity:1;transform:none}}
      @keyframes out{to{opacity:0;transform:scale(.97);height:0;padding:0;margin:0;border-width:0}}
      .badge{flex:none;width:42px;height:42px;border-radius:12px;display:grid;place-items:center;font-size:10.5px;font-weight:600;
        letter-spacing:.04em;text-transform:uppercase;color:#0E1015}
      .meta{flex:1;min-width:0}
      .name{font-size:14.5px;font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
      .sub{font-size:12.5px;color:var(--muted);margin-top:2px;display:flex;gap:6px;align-items:center}
      .bar{height:4px;border-radius:4px;background:rgba(255,255,255,.07);overflow:hidden;margin-top:8px}
      .bar i{display:block;height:100%;width:0;background:var(--accent);border-radius:4px;transition:width .15s linear}
      .act{flex:none;width:38px;height:38px;border-radius:12px;display:grid;place-items:center;background:var(--surface2);border:1px solid var(--stroke)}
      .row:active .act{transform:scale(.94)}
      .ok{color:var(--accent);display:inline-flex;align-items:center;gap:4px;font-weight:500} .err{color:var(--danger)}
      .ok svg{flex:none}
      .section-head .all{display:inline-flex;align-items:center;gap:6px;border:1px solid var(--stroke);background:var(--surface);
        color:var(--text);font:inherit;font-size:12.5px;font-weight:500;padding:6px 11px;border-radius:999px;cursor:pointer;transition:color .2s,background .2s}
      .section-head .all:active{transform:scale(.96)}
      .section-head .all.done{color:var(--accent);background:rgba(61,220,151,.08);border-color:rgba(61,220,151,.25);cursor:default}
      .section-head .all.busy{color:var(--muted);cursor:default}
      .act{transition:background .25s,color .25s,border-color .25s}
      .row.done .act{color:var(--accent);background:rgba(61,220,151,.1);border-color:rgba(61,220,151,.3)}
      .row.done .name{color:var(--muted)}
      .auto{display:flex;align-items:center;gap:12px;margin:0 0 10px;padding:12px 14px;border-radius:16px;background:var(--surface);border:1px solid var(--stroke);cursor:pointer}
      .auto-text{flex:1;min-width:0;display:flex;flex-direction:column;gap:2px}
      .auto-text b{font-weight:500;font-size:14px}
      .auto-text small{color:var(--muted);font-size:12.5px}
      .auto input{position:absolute;opacity:0;pointer-events:none}
      .switch{flex:none;position:relative;width:44px;height:26px;border-radius:999px;background:rgba(255,255,255,.12);transition:background .25s}
      .switch::after{content:"";position:absolute;top:3px;left:3px;width:20px;height:20px;border-radius:50%;background:#fff;
        box-shadow:0 1px 3px rgba(0,0,0,.35);transition:transform .25s cubic-bezier(.2,.8,.2,1)}
      .auto input:checked + .switch{background:var(--accent)}
      .auto input:checked + .switch::after{transform:translateX(18px)}
      .auto input:focus-visible + .switch{outline:2px solid rgba(61,220,151,.6);outline-offset:2px}
      .spin{width:16px;height:16px;border-radius:50%;border:2px solid rgba(255,255,255,.15);border-top-color:var(--accent);animation:spin .8s linear infinite}
      @keyframes spin{to{transform:rotate(360deg)}}
      .me{background:none;border:0;padding:0;font:inherit;color:var(--muted);cursor:pointer;display:inline-flex;align-items:center;gap:4px}
      .me b{font-weight:500;color:var(--text)}
      .namecard{margin:0 0 16px;padding:16px;border-radius:18px;background:var(--surface);border:1px solid var(--stroke);animation:in .35s cubic-bezier(.2,.8,.2,1) both}
      .namecard[hidden]{display:none}
      .namecard h4{margin:0 0 4px;font-size:15px;font-weight:600}
      .namecard p{margin:0 0 12px;color:var(--muted);font-size:13px}
      .namerow{display:flex;gap:8px}
      .namerow input{flex:1;min-width:0;background:var(--bg);border:1px solid var(--stroke);border-radius:12px;padding:11px 12px;color:var(--text);font:inherit;outline:none;transition:border-color .2s}
      .namerow input:focus{border-color:rgba(61,220,151,.55)}
      .btn{border:0;border-radius:12px;padding:0 16px;font:inherit;font-weight:600;color:#0E1015;background:var(--accent);cursor:pointer}
      .btn:active{transform:scale(.97)}
      .link{background:none;border:0;color:var(--muted);font:inherit;font-size:12.5px;margin-top:10px;padding:0;cursor:pointer}
      .empty{padding:26px 16px;text-align:center;color:var(--muted);font-size:13.5px;border:1px dashed var(--stroke);border-radius:16px}

      .locked{position:fixed;inset:0;display:none;place-items:center;background:var(--bg);padding:30px;text-align:center;z-index:5}
      .locked.show{display:grid}
      .locked h2{margin:16px 0 6px;font-size:19px} .locked p{color:var(--muted);margin:0;font-size:14px;max-width:300px}
      footer{margin-top:34px;text-align:center;color:var(--muted);font-size:12px;opacity:.7}
    </style>
    </head>
    <body>
    <div class="wrap">
      <header>
        <img class="logo" src="/icon.png" alt="" width="42" height="42">
        <div class="title"><h1>ShareIt</h1><p><button class="me" id="me" type="button">{{HOST}}<span id="meName"></span></button></p></div>
        <div class="pill" id="pill"><span class="dot"></span><span id="pillText">Live</span></div>
      </header>

      <form class="namecard" id="namecard" hidden>
        <h4>Name this device</h4>
        <p>So {{HOST}} knows who's connected.</p>
        <div class="namerow"><input id="nameInput" maxlength="40" placeholder="e.g. Pixel 8 Pro" autocomplete="off" enterkeyhint="done"><button class="btn" type="submit">Save</button></div>
        <button class="link" id="nameSkip" type="button">Not now</button>
      </form>

      <label class="drop" id="drop">
        <input type="file" id="picker" multiple>
        <div class="bubble"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#0E1015" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M12 19V5M5 12l7-7 7 7"/></svg></div>
        <h2>Send to Mac</h2>
        <p>Tap to choose photos, videos or any files</p>
      </label>

      <div class="section" id="upSection" hidden>
        <div class="section-head"><h3>Sending</h3><span id="upCount"></span></div>
        <div class="list" id="uploads"></div>
      </div>

      <div class="section">
        <div class="section-head"><h3>From your Mac</h3><button class="all" id="dlAll" type="button" hidden></button></div>
        <label class="auto" for="autoToggle">
          <span class="auto-text"><b>Auto-download</b><small>New files from your Mac save automatically while this page is open</small></span>
          <input type="checkbox" id="autoToggle"><span class="switch" aria-hidden="true"></span>
        </label>
        <div class="list" id="files"><div class="empty" id="empty">Files you drop into ShareIt on your Mac will appear here.</div></div>
      </div>

      <footer>Transfers stay on your local network.</footer>
    </div>

    <div class="locked" id="locked">
      <div>
        <div class="bubble"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#0E1015" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg></div>
        <h2>Link expired</h2>
        <p>Scan the QR code in the ShareIt menu on your Mac to reconnect.</p>
      </div>
    </div>

    <script>
    (() => {
      const key = new URLSearchParams(location.search).get('k') || '';
      const api = p => p + (p.includes('?') ? '&' : '?') + 'k=' + encodeURIComponent(key);
      const store = { get: k => { try { return localStorage.getItem(k) || ''; } catch (e) { return ''; } },
                      set: (k, v) => { try { localStorage.setItem(k, v); } catch (e) {} } };
      let myName = store.get('shareit.name');
      const $ = id => document.getElementById(id);
      const esc = s => s.replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
      const fmt = n => { if (n < 1024) return n + ' B'; const u = ['KB','MB','GB','TB']; let i = -1; do { n /= 1024; i++ } while (n >= 1024 && i < u.length - 1); return n.toFixed(n < 10 ? 1 : 0) + ' ' + u[i]; };
      const ext = name => { const m = /\.([a-z0-9]{1,5})$/i.exec(name); return m ? m[1].toLowerCase() : ''; };
      const palette = e => {
        if (/^(jpe?g|png|gif|heic|webp|bmp|svg|tiff?)$/.test(e)) return '#3DDC97';
        if (/^(mp4|mov|mkv|avi|webm|m4v|3gp)$/.test(e)) return '#4C8DFF';
        if (/^(mp3|m4a|wav|flac|aac|ogg|opus)$/.test(e)) return '#C084FC';
        if (/^(zip|rar|7z|tar|gz|apk|dmg)$/.test(e)) return '#FBBF24';
        if (/^(pdf|docx?|xlsx?|pptx?|txt|md|csv|pages|key|numbers)$/.test(e)) return '#FF8A65';
        return '#9AA3B5';
      };
      const badge = name => { const e = ext(name); return `<div class="badge" style="background:${palette(e)}">${esc(e.slice(0,4) || 'file')}</div>`; };
      const checkIcon = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
      const editIcon = '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M4 20h4L19 9l-4-4L4 16v4z"/></svg>';
      const dlIcon = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 5v14M5 12l7 7 7-7"/></svg>';

      // ---- Files from Mac (keyed diff so rows animate smoothly)
      const rows = new Map();
      const tapped = new Map();          // id -> time the download was started here (until the Mac confirms)
      let lastFiles = [];

      function stateOf(f) {
        if (f.downloaded) { tapped.delete(f.id); }
        if (f.downloading || (tapped.has(f.id) && Date.now() - tapped.get(f.id) < 8000)) return 'busy';
        return f.downloaded ? 'done' : 'idle';
      }

      function paintRow(el, f) {
        const st = stateOf(f);
        if (el.dataset.state === st) return;
        el.dataset.state = st;
        el.classList.toggle('done', st === 'done');
        el.querySelector('.sub').innerHTML =
          st === 'done' ? `${fmt(f.size)} · <span class="ok">${checkIcon}Downloaded</span>` :
          st === 'busy' ? `${fmt(f.size)} · Downloading…` : fmt(f.size);
        el.querySelector('.act').innerHTML = st === 'done' ? checkIcon : st === 'busy' ? '<span class="spin"></span>' : dlIcon;
      }

      function paintAll(files) {
        const btn = $('dlAll');
        if (!files.length) { btn.hidden = true; return; }
        const states = files.map(stateOf);
        const idle = states.filter(s => s === 'idle').length;
        const done = states.filter(s => s === 'done').length;
        btn.hidden = false;
        btn.className = 'all' + (idle ? '' : done === files.length ? ' done' : ' busy');
        btn.innerHTML = idle
          ? `${dlIcon.replace(/18/g, '14')}${idle === files.length ? 'Download all' : `Download ${idle} more`}`
          : done === files.length ? `${checkIcon}All downloaded` : '<span class="spin" style="width:12px;height:12px"></span>Downloading…';
      }

      // ---- Auto-download: each new file is tried once per page session while the page is visible
      let auto = store.get('shareit.auto') !== '0';
      const attempted = new Set((() => { try { return JSON.parse(sessionStorage.getItem('shareit.attempted') || '[]'); } catch (e) { return []; } })());
      const saveAttempted = () => { try { sessionStorage.setItem('shareit.attempted', JSON.stringify([...attempted].slice(-500))); } catch (e) {} };
      $('autoToggle').checked = auto;
      $('autoToggle').addEventListener('change', e => {
        auto = e.target.checked;
        store.set('shareit.auto', auto ? '1' : '0');
        if (auto) autoDownload(lastFiles);
      });

      function autoDownload(files) {
        if (!auto || document.hidden) return;
        const todo = files.filter(f => !attempted.has(f.id) && stateOf(f) === 'idle');
        if (!todo.length) return;
        todo.forEach(f => attempted.add(f.id));
        saveAttempted();
        todo.forEach((f, i) => setTimeout(() => { startDownload(f); renderFiles(lastFiles); }, i * 700));
      }

      function startDownload(f) {
        const a = document.createElement('a');
        a.href = api('/api/file/' + encodeURIComponent(f.id));
        a.download = f.name;
        document.body.appendChild(a); a.click(); a.remove();
        tapped.set(f.id, Date.now());
      }

      $('dlAll').addEventListener('click', () => {
        const todo = lastFiles.filter(f => stateOf(f) === 'idle');
        todo.forEach((f, i) => setTimeout(() => { startDownload(f); renderFiles(lastFiles); }, i * 700));
      });

      function renderFiles(files) {
        lastFiles = files;
        const list = $('files');
        const seen = new Set();
        files.forEach((f, i) => {
          seen.add(f.id);
          let el = rows.get(f.id);
          if (!el) {
            el = document.createElement('a');
            el.className = 'row';
            el.href = api('/api/file/' + encodeURIComponent(f.id));
            el.setAttribute('download', f.name);
            el.innerHTML = `${badge(f.name)}<div class="meta"><div class="name">${esc(f.name)}</div><div class="sub">${fmt(f.size)}</div></div><div class="act">${dlIcon}</div>`;
            el.addEventListener('click', () => { tapped.set(f.id, Date.now()); setTimeout(() => renderFiles(lastFiles), 0); });
            rows.set(f.id, el);
          }
          paintRow(el, f);
          if (list.children[i] !== el) list.insertBefore(el, list.children[i] || null);
        });
        for (const [id, el] of rows) if (!seen.has(id)) { rows.delete(id); el.classList.add('leave'); setTimeout(() => el.remove(), 260); }
        $('empty').style.display = files.length ? 'none' : '';
        if (!files.length && !list.contains($('empty'))) list.appendChild($('empty'));
        paintAll(files);
      }

      // ---- Device name (Chrome hides the phone model, so we ask once)
      let guess = '';
      function renderMe(s) {
        guess = s.you || '';
        $('meName').innerHTML = guess ? ` · as <b>${esc(guess)}</b> ${editIcon}` : '';
        if (s.generic && !myName && !store.get('shareit.nameSkipped') && $('namecard').hidden) openNameCard();
      }
      function openNameCard() {
        $('nameInput').value = myName;
        $('namecard').hidden = false;
      }
      $('me').addEventListener('click', () => { openNameCard(); $('nameInput').value = myName || guess; $('nameInput').focus(); $('nameInput').select(); });
      $('namecard').addEventListener('submit', e => {
        e.preventDefault();
        const v = $('nameInput').value.trim();
        if (!v) return;
        myName = v; store.set('shareit.name', v);
        $('namecard').hidden = true; $('nameInput').blur();
        $('meName').innerHTML = ` · as <b>${esc(v)}</b> ${editIcon}`;
        clearTimeout(pollTimer); poll();
      });
      $('nameSkip').addEventListener('click', () => { store.set('shareit.nameSkipped', '1'); $('namecard').hidden = true; });

      // ---- Live state polling
      let stopped = false, pollTimer = 0;
      function setOnline(on) {
        $('pill').classList.toggle('off', !on);
        $('pillText').textContent = on ? 'Live' : 'Reconnecting…';
      }
      async function poll() {
        if (stopped) return;
        try {
          const r = await fetch(api('/api/state' + (myName ? '?n=' + encodeURIComponent(myName) : '')), { cache: 'no-store' });
          if (r.status === 401) { stopped = true; $('locked').classList.add('show'); return; }
          const s = await r.json();
          setOnline(true);
          renderFiles(s.files || []);
          autoDownload(s.files || []);
          renderMe(s);
        } catch (e) { setOnline(false); }
        clearTimeout(pollTimer);
        pollTimer = setTimeout(poll, document.hidden ? 5000 : 1500);
      }
      document.addEventListener('visibilitychange', () => { if (!document.hidden && !stopped) { clearTimeout(pollTimer); poll(); } });
      if (!key) { $('locked').classList.add('show'); } else { poll(); }

      // ---- Uploads (sequential queue, raw body for streaming + progress)
      const queue = []; let busy = false, pending = 0;
      function addFiles(fileList) {
        if (!fileList || !fileList.length) return;
        $('upSection').hidden = false;
        for (const file of fileList) {
          const el = document.createElement('div');
          el.className = 'row';
          el.innerHTML = `${badge(file.name)}<div class="meta"><div class="name">${esc(file.name)}</div><div class="sub"><span class="st">Waiting…</span></div><div class="bar"><i></i></div></div>`;
          $('uploads').prepend(el);
          queue.push({ file, el }); pending++;
        }
        updateCount(); next();
      }
      function updateCount() { $('upCount').textContent = pending ? pending + ' left' : 'Done'; }
      function next() {
        if (busy || !queue.length) return;
        busy = true;
        const { file, el } = queue.shift();
        const st = el.querySelector('.st'), bar = el.querySelector('.bar i');
        const xhr = new XMLHttpRequest();
        const t0 = performance.now();
        xhr.open('POST', api('/api/upload?name=' + encodeURIComponent(file.name)));
        xhr.setRequestHeader('Content-Type', 'application/octet-stream');
        xhr.upload.onprogress = e => {
          if (!e.lengthComputable) return;
          const pct = e.loaded / e.total * 100;
          bar.style.width = pct + '%';
          const secs = (performance.now() - t0) / 1000;
          st.textContent = `${fmt(e.loaded)} of ${fmt(e.total)}` + (secs > .5 ? ` · ${fmt(e.loaded / secs)}/s` : '');
        };
        const done = ok => {
          bar.style.width = ok ? '100%' : bar.style.width;
          st.innerHTML = ok ? `<span class="ok">${checkIcon}Sent</span> · ${fmt(file.size)}` : '<span class="err">Failed — tap Send to retry</span>';
          setTimeout(() => { const b = el.querySelector('.bar'); if (b) b.remove(); }, 600);
          busy = false; pending--; updateCount(); next();
        };
        xhr.onload = () => done(xhr.status === 200);
        xhr.onerror = () => done(false);
        xhr.send(file);
      }

      const picker = $('picker');
      picker.addEventListener('change', () => { addFiles(picker.files); picker.value = ''; });
      const drop = $('drop');
      ['dragenter','dragover'].forEach(t => drop.addEventListener(t, e => { e.preventDefault(); drop.classList.add('over'); }));
      ['dragleave','drop'].forEach(t => drop.addEventListener(t, e => { e.preventDefault(); drop.classList.remove('over'); }));
      drop.addEventListener('drop', e => addFiles(e.dataTransfer.files));
      window.addEventListener('beforeunload', e => { if (busy) { e.preventDefault(); e.returnValue = ''; } });
    })();
    </script>
    </body>
    </html>
    """##
}
