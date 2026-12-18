@echo off

chcp 65001 >nul

set "SELF=%~f0"

powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ((Get-Content -LiteralPath $env:SELF -Raw -Encoding UTF8) -split '#PS#')[-1]"

pause

exit /b

#PS#

$ErrorActionPreference = 'Stop'

$root = (Split-Path -Parent $env:SELF).TrimEnd('\') + '\'

$dataFile = Join-Path $root 'site-data.json'

$uploadDir = Join-Path $root 'uploads'

$url = $null



# === MA KICH HOAT ADMIN (6 - 15 chu hoac so, ban co the doi tai day) ===

$adminCode = 'MVP2026ADMIN'

$adminCodeFile = Join-Path $root 'admin-code.txt'

if (Test-Path -LiteralPath $adminCodeFile -PathType Leaf) {

  $savedCode = ([IO.File]::ReadAllText($adminCodeFile, [Text.Encoding]::UTF8)).Trim()

  if ($savedCode -match '^[A-Za-z0-9]{6,15}$') { $adminCode = $savedCode }

}

if ($adminCode -notmatch '^[A-Za-z0-9]{6,15}$') {

  Write-Host 'LOI: $adminCode phai gom 6-15 chu hoac so (khong dau cach).'

  return

}



# === TAI KHOAN GOOGLE DUOC CAP QUYEN ADMIN SAN (them/bot email tai day, moi email mot dong) ===

$seedAdmins = @(

  'vansang2019lk@gmail.com'

)



# Khoi tao du lieu mac dinh neu chua co site-data.json

function Load-SiteData {

  if (Test-Path -LiteralPath $dataFile -PathType Leaf) {

    try {

      $raw = [IO.File]::ReadAllText($dataFile, [Text.Encoding]::UTF8)

      if ($raw.Trim()) { return ($raw | ConvertFrom-Json) }

    } catch {}

  }

  return [PSCustomObject]@{

    admins          = @($seedAdmins)

    config          = [PSCustomObject]@{

      googleClientId = ''

      email          = ''

      version        = ''

      size           = '50 MB'

      os             = ''

      updated        = ''

      qrImage        = ''

      android        = ''

      ios            = ''

      guide          = ''

      privacy        = ''

      terms          = ''

      termsText      = ''

      privacyText    = ''

      facebook       = ''

      instagram      = ''

      youtube        = ''

      tiktok         = ''

    }

    hero            = [PSCustomObject]@{ title = ''; lead = ''; desc = ''; slogan = '' }

    customDownloads = @()

    customSections  = @()

    customFaqs      = @()

    customGallery   = @()

  }

}



function Save-SiteData($obj) {

  $json = ConvertTo-Json -InputObject $obj -Depth 10

  [IO.File]::WriteAllText($dataFile, $json, [Text.UTF8Encoding]::new($false))

}



$script:siteData = Load-SiteData



# Tu dong cap quyen Admin cho cac tai khoan trong $seedAdmins

$curAdmins = @($script:siteData.admins | Where-Object { $_ })

$seedChanged = $false

foreach ($e in $seedAdmins) {

  if (-not ($curAdmins | Where-Object { $_.ToString().ToLower() -eq $e.ToLower() })) {

    $curAdmins += $e

    $seedChanged = $true

  }

}

if ($seedChanged) {

  $script:siteData | Add-Member -NotePropertyName admins -NotePropertyValue $curAdmins -Force

  Save-SiteData $script:siteData

}

$script:adminTokens = @{}



function Read-JsonBody($req) {

  $reader = New-Object IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)

  $text = $reader.ReadToEnd()

  $reader.Close()

  if (-not $text.Trim()) { return $null }

  return ($text | ConvertFrom-Json)

}



function Send-Json($res, $obj, [int]$code = 200) {

  $res.StatusCode = $code

  $res.ContentType = 'application/json; charset=utf-8'

  $json = ConvertTo-Json -InputObject $obj -Depth 10

  $bytes = [Text.Encoding]::UTF8.GetBytes($json)

  $res.OutputStream.Write($bytes, 0, $bytes.Length)

}



function Test-IsAdmin($req, $emailParam = '') {

  $tok = $req.Headers['X-Admin-Token']

  if ($tok -and $script:adminTokens.ContainsKey($tok)) { return $true }

  $em = ($req.Headers['X-Admin-Email'])

  if (-not $em) { $em = $emailParam }

  if ($em) {

    $emLower = $em.Trim().ToLower()

    $admins = @($script:siteData.admins)

    foreach ($a in $admins) {

      if ($a -and $a.ToString().ToLower() -eq $emLower) { return $true }

    }

  }

  return $false

}



$cmsScript = @'

(function(){

  const $ = s => document.querySelector(s);

  const $$ = s => [...document.querySelectorAll(s)];

  const TOKEN_KEY = 'pocketus_admin_token';

  const USER_KEY = 'pocketus_google_user';



  let siteData = {

    admins: [], config: {}, hero: {},

    customDownloads: [], customSections: [], customFaqs: [], customGallery: []

  };

  let isAdmin = false;



  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

  const arr = v => Array.isArray(v) ? v : (v ? [v] : []);

  const safeUrl = u => {

    const s = String(u || '').trim();

    if (!s) return '';

    if (/^(https?:\/\/|\/|#|\.\/)/i.test(s)) return s;

    return '';

  };

  const getUser = () => {

    try { return JSON.parse(localStorage.getItem(USER_KEY) || 'null'); } catch { return null; }

  };

  const getToken = () => localStorage.getItem(TOKEN_KEY) || '';



  const showToast = msg => {

    if (typeof toast === 'function') return toast(msg);

    alert(msg);

  };



  /* 1. CSS cho Admin Button + Drawer + Custom Sections */

  const st = document.createElement('style');

  st.textContent = `

    .cms-fab{position:fixed;left:18px;bottom:20px;z-index:85;display:inline-flex;align-items:center;gap:8px;min-height:42px;padding:0 16px;border-radius:99px;background:rgba(7,22,58,.9);color:#fff;border:1px solid rgba(255,255,255,.25);backdrop-filter:blur(12px);font:600 13.5px/1 "Be Vietnam Pro",system-ui,sans-serif;box-shadow:0 14px 30px -10px rgba(0,0,0,.45);cursor:pointer;transition:transform .2s,background .2s}

    .cms-fab:hover{transform:translateY(-2px);background:#0d255c}

    .cms-fab.active{background:linear-gradient(120deg,#059669,#10b981);border-color:transparent}

    .cms-ov{position:fixed;inset:0;z-index:118;display:none;justify-content:flex-end;background:rgba(4,10,30,.65);backdrop-filter:blur(6px)}

    .cms-ov.on{display:flex;overflow:hidden;overscroll-behavior:none;touch-action:pan-y}

    .cms-dw{width:min(560px,100vw);height:100%;min-height:0;max-height:100dvh;overflow:hidden;overscroll-behavior:contain;touch-action:pan-y;background:#fff;color:#0a1a3f;display:flex;flex-direction:column;box-shadow:-20px 0 60px -15px rgba(0,0,0,.45);font-family:"Be Vietnam Pro",system-ui,sans-serif;position:relative}

    .cms-dw.wide{width:min(1180px,96vw);height:96dvh;max-height:96dvh;margin:auto;border-radius:18px;box-shadow:0 24px 80px rgba(0,0,0,.5)} .cms-ov.wide-mode{justify-content:center;align-items:center;padding:2vh 2vw} .cms-hd-actions{display:flex;align-items:center;gap:8px} .cms-expand{height:36px;padding:0 12px;border:0;border-radius:10px;background:#e9eef9;color:#172957;font-size:12px;font-weight:700;cursor:pointer} .cms-x{width:36px;height:36px;border:0;border-radius:10px;background:#e9eef9;display:grid;place-items:center;font-size:16px;cursor:pointer;color:#172957} @media(max-width:700px){.cms-dw,.cms-dw.wide{width:100vw;height:100dvh;max-height:100dvh;border-radius:0;margin:0}.cms-ov.wide-mode{padding:0}.cms-bd{padding:14px}.cms-hd{padding:12px 14px}.cms-ft{padding:10px 14px}}\n    .cms-hd{flex:0 0 auto;padding:14px 20px;border-bottom:1px solid #e5eaf5;display:flex;align-items:center;justify-content:space-between;gap:12px;background:#f8faff}

    .cms-hd h3{font-size:18px;margin:0}

    .cms-x{width:34px;height:34px;border-radius:50%;background:#e9eef9;display:grid;place-items:center;font-size:16px;cursor:pointer}

    .cms-bd{display:flex;flex:1 1 auto;flex-direction:column;gap:16px;min-height:0;height:auto;overflow-y:auto;overflow-x:hidden;overscroll-behavior:contain;-webkit-overflow-scrolling:touch;touch-action:pan-y;padding:20px 22px;scrollbar-gutter:stable;position:relative}

    .cms-ft{flex:0 0 auto;padding:12px 20px;border-top:1px solid #e5eaf5;display:flex;gap:10px;justify-content:flex-end;background:#f8faff}

    .cms-tabs{display:flex;gap:6px;flex-wrap:wrap}

    .cms-tb{padding:7px 13px;border-radius:99px;background:#eef2fb;font-size:13px;font-weight:600;color:#344267;cursor:pointer}

    .cms-tb.on{background:linear-gradient(120deg,#1f6bff,#f2455c 60%,#ff8a3d);color:#fff}

    .cms-card{padding:14px;border-radius:16px;border:1px solid #dce3f3;background:#fbfcff;display:grid;gap:10px}

    .cms-card h4{font-size:14.5px;margin:0;color:#0a1a3f}

    details.cms-card{display:block;padding:0;overflow:hidden}

    details.cms-card>summary{list-style:none;cursor:pointer;padding:13px 15px;font-weight:700;font-size:14px;color:#0a1a3f;display:flex;align-items:center;justify-content:space-between;gap:12px}

    details.cms-card>summary::-webkit-details-marker{display:none}

    details.cms-card>summary:after{content:'＋';font-size:17px;color:#2563eb}

    details.cms-card[open]>summary:after{content:'−'}

    details.cms-card>.cms-card-in{padding:0 14px 14px;display:grid;gap:10px}

    .cms-bd>*{flex:0 0 auto;min-width:0}.cms-bd details.cms-card[open]>.cms-card-in{max-height:none;overflow:visible}.cms-hint{font-size:12px;color:#64748b;margin:0;line-height:1.5}
    @media(max-width:700px){.cms-dw,.cms-dw.wide{width:100vw;height:100dvh;max-height:100dvh;border-radius:0;margin:0}.cms-ov.wide-mode{padding:0}.cms-hd{padding:12px 14px}.cms-bd{padding:14px}.cms-ft{padding:10px 14px}.cms-expand{font-size:11px;padding:0 9px}}


    .cms-lbl{font-size:12.5px;font-weight:600;color:#415075;display:grid;gap:4px}

    .cms-in,.cms-ta,.cms-sel{width:100%;padding:9px 12px;border-radius:10px;border:1.5px solid #cfd8ec;font:inherit;font-size:13.5px;color:#0a1a3f;background:#fff}

    .cms-ta{min-height:76px;resize:vertical}

    .cms-row2{display:grid;grid-template-columns:1fr 1fr;gap:10px}

    .cms-btn{display:inline-flex;align-items:center;justify-content:center;gap:6px;min-height:38px;padding:0 16px;border-radius:99px;font-size:13.5px;font-weight:600;cursor:pointer;border:0}

    .cms-btn.pri{background:linear-gradient(120deg,#1f6bff,#f2455c 60%,#ff8a3d);color:#fff}

    .cms-btn.sec{background:#e9eef9;color:#172957}

    .cms-btn.del{background:#fee2e2;color:#b91c1c;min-height:30px;padding:0 12px;font-size:12px}

    .cms-list-item{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:10px 12px;border-radius:12px;background:#fff;border:1px solid #e2e8f5;font-size:13px}

    .cms-badge{padding:6px 12px;border-radius:12px;font-size:13px;background:#ecfdf5;color:#065f46;border:1px solid #a7f3d0;display:flex;justify-content:space-between;align-items:center;gap:8px}

    .cms-warn{padding:12px;border-radius:12px;background:#fff7ed;border:1px solid #fed7aa;color:#9a3412;font-size:13px;line-height:1.5}

    .cms-sec{padding:56px 0}

    .cms-sec.dark{background:#07163a;color:#fff;--mut:#b9c4e4}

    .cms-sec.sand{background:#f1ede6}

    .cms-sec-box{padding:32px;border-radius:26px;background:rgba(255,255,255,.72);border:1px solid rgba(255,255,255,.85);box-shadow:0 20px 44px -22px rgba(10,26,63,.28)}

    .cms-sec.dark .cms-sec-box{background:rgba(255,255,255,.07);border-color:rgba(255,255,255,.16)}

    @media(max-width:560px){.cms-row2{grid-template-columns:1fr}}

  `;

  document.head.appendChild(st);



  /* 2. Ap dung du lieu tu site-data.json len trang web */

  function applySiteData(d){

    siteData = d || siteData;

    const cfg = siteData.config || {};



    if (typeof CONFIG !== 'undefined') {

      if (cfg.googleClientId !== undefined && cfg.googleClientId !== '') CONFIG.googleClientId = cfg.googleClientId;

      if (cfg.email !== undefined && cfg.email !== '') CONFIG.email = cfg.email;

      ['android','ios','guide','privacy','terms'].forEach(k => {

        if (cfg[k] !== undefined && cfg[k] !== '') CONFIG.links[k] = cfg[k];

      });

      ['facebook','instagram','youtube','tiktok'].forEach(k => {

        if (cfg[k] !== undefined && cfg[k] !== '') CONFIG.social[k] = cfg[k];

      });

      ['version','size','os','updated','qrImage'].forEach(k => {

        if (cfg[k] !== undefined && cfg[k] !== '') CONFIG.app[k] = cfg[k];

      });

      if (cfg.termsText) {

        const box = $('#terms .gl');

        if (box) box.innerHTML = cfg.termsText.split(/\r?\n/).filter(Boolean).map(line => `<p style="white-space:pre-line;margin:0 0 12px">${esc(line)}</p>`).join('');

      }

      if (cfg.privacyText) {

        let privacy = $('#privacy');

        if (!privacy) {

          privacy = document.createElement('section');

          privacy.id = 'privacy';

          privacy.className = 'alt';

          privacy.innerHTML = `<div class="w"><div class="hd2"><p class="ey">Thông tin pháp lý</p><h2>Chính sách bảo mật</h2></div><div class="gl" style="padding:clamp(20px,4vw,34px)"></div></div>`;

          const terms = $('#terms');

          if (terms?.parentNode) terms.parentNode.insertBefore(privacy, terms.nextSibling);

        }

        const box = privacy.querySelector('.gl');

        if (box) box.innerHTML = cfg.privacyText.split(/\r?\n/).filter(Boolean).map(line => `<p style="white-space:pre-line;margin:0 0 12px">${esc(line)}</p>`).join('');

      }

      const privacyLink = document.querySelector('[data-k="privacy"]');

      if (privacyLink && cfg.privacyText) privacyLink.href = '#privacy';



      $$('[data-c]').forEach(el => {

        if (CONFIG.app[el.dataset.c]) el.textContent = CONFIG.app[el.dataset.c];

      });

      const em = $('#em');

      if (em && CONFIG.email) { em.textContent = CONFIG.email; em.href = 'mailto:' + CONFIG.email; }

      if (CONFIG.app.qrImage && $('#qr')) {

        $('#qr').innerHTML = `<img src="${esc(CONFIG.app.qrImage)}" alt="QR Code">`;

      }

      $$('[data-k]').forEach(a => {

        const u = CONFIG.links[a.dataset.k] || CONFIG.social[a.dataset.k];

        if (u) {

          a.href = u;

          a.target = '_blank';

          a.rel = 'noopener';

        }

      });

    }



    // Cap nhat Hero neu Admin co chinh sua

    const h = siteData.hero || {};

    const heroSec = $('.hero');

    if (heroSec) {

      if (h.title) { const el = heroSec.querySelector('h1'); if (el) el.textContent = h.title; }

      if (h.lead) { const el = heroSec.querySelector('.lead'); if (el) el.textContent = h.lead; }

      if (h.desc) { const ps = heroSec.querySelectorAll('p'); if (ps[1]) ps[1].textContent = h.desc; }

      if (h.slogan) { const el = heroSec.querySelector('.slg'); if (el) el.textContent = h.slogan; }

    }



    // Render cac nut tai file tuy chinh them vao .dbt

    const dbt = $('.dbt');

    if (dbt) {

      dbt.querySelectorAll('.cms-dl-extra').forEach(el => el.remove());

      arr(siteData.customDownloads).forEach(item => {

        const url = safeUrl(item.url);

        if (!item.label || !url) return;

        const btn = document.createElement('button');

        btn.type = 'button';

        btn.className = 'bt ol cms-dl-extra';

        btn.innerHTML = `<svg class="ic" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 4v11m0 0 4-4m-4 4-4-4M5 20h14"/></svg><span>${esc(item.label)}</span>`;

        btn.onclick = () => {

          const u = getUser();

          if (!u) {

            if (typeof openAuthModal === 'function') {

              if (typeof FILE_META !== 'undefined') FILE_META['custom_' + item.id] = { label: item.label, filename: item.label };

              if (typeof CONFIG !== 'undefined') CONFIG.links['custom_' + item.id] = url;

              openAuthModal('custom_' + item.id);

            } else {

              showToast('Vui long dang nhap Google truoc khi tai file.');

            }

          } else {

            const a = document.createElement('a');

            a.href = url;

            a.download = '';

            if (/^https?:\/\//i.test(url)) a.target = '_blank';

            a.rel = 'noopener';

            document.body.appendChild(a);

            a.click();

            a.remove();

            showToast('Dang tai xuong: ' + item.label);

          }

        };

        dbt.appendChild(btn);

      });

    }



    // Render FAQ tuy chinh

    const fq = $('#fq');

    if (fq) {

      fq.querySelectorAll('.cms-faq-extra').forEach(el => el.remove());

      arr(siteData.customFaqs).forEach((q, idx) => {

        if (!q.q || !q.a) return;

        const div = document.createElement('div');

        div.className = 'gl fi cms-faq-extra';

        const cid = 'cmsa_' + idx;

        div.innerHTML = `<h3 style="font-size:inherit"><button class="q" aria-expanded="false" aria-controls="${cid}">${esc(q.q)}<svg class="ic" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M12 5v14M5 12h14"/></svg></button></h3><div class="a" id="${cid}" role="region"><div><p>${esc(q.a)}</p></div></div>`;

        fq.appendChild(div);

      });

    }



    // Render Gallery tuy chinh

    const ms = $('#ms');

    if (ms) {

      ms.querySelectorAll('.cms-gal-extra').forEach(el => el.remove());

      arr(siteData.customGallery).forEach(g => {

        if (!g.title) return;

        let idx = -1;

        if (typeof GAL !== 'undefined') {

          idx = GAL.findIndex(x => x[0] === g.title && x[1] === (g.caption || '') && x[4] === (g.image || ''));

          if (idx === -1) {

            GAL.push([g.title, g.caption || '', 230, 3, safeUrl(g.image)]);

            idx = GAL.length - 1;

          }

        }

        const btn = document.createElement('button');

        btn.className = 'cms-gal-extra';

        if (idx >= 0) btn.dataset.i = idx;

        const bgStyle = safeUrl(g.image)

          ? `url(${esc(safeUrl(g.image))}) center/cover`

          : 'linear-gradient(135deg,#1f6bff,#f2455c 60%,#ff8a3d)';

        btn.innerHTML = `<span class="mi" style="height:230px;background:${bgStyle}"></span><em>${esc(g.title)}<small>${esc(g.caption || '')}</small></em>`;

        ms.appendChild(btn);

      });

    }



    // Render cac phan/muc noi dung moi do Admin them

    $$('.cms-sec').forEach(el => el.remove());

    const anchor = $('#support') || $('main')?.lastElementChild;

    arr(siteData.customSections).forEach(sec => {

      if (!sec.title && !sec.body) return;

      const s = document.createElement('section');

      const theme = sec.theme === 'dark' ? 'dark' : (sec.theme === 'sand' ? 'sand' : '');

      s.className = `cms-sec ${theme}`;

      const btnUrl = safeUrl(sec.btnUrl);

      s.innerHTML = `

        <div class="w">

          <div class="cms-sec-box">

            ${sec.eyebrow ? `<p class="ey">${esc(sec.eyebrow)}</p>` : ''}

            ${sec.title ? `<h2>${esc(sec.title)}</h2>` : ''}

            ${sec.body ? `<p style="white-space:pre-line;font-size:15.5px;margin-bottom:${btnUrl ? '18px' : '0'}">${esc(sec.body)}</p>` : ''}

            ${(sec.btnText && btnUrl) ? `<a class="bt p" href="${esc(btnUrl)}" ${/^https?:\/\//i.test(btnUrl) ? 'target="_blank" rel="noopener"' : ''}>${esc(sec.btnText)}</a>` : ''}

          </div>

        </div>`;

      if (anchor && anchor.parentNode) anchor.parentNode.insertBefore(s, anchor);

      else $('main')?.appendChild(s);

    });

    applyInlineEdits();

  }





  /* 2B. Sua noi dung truc tiep ngay tren trang */

  let inlineEditMode = false;

  let inlineToolbar = null;

  function applyInlineEdits(){

    const edits = siteData.inlineEdits || {};

    const selectors = ['main h1','main h2','main h3','main h4','main p','main .ey'];

    selectors.forEach(sel => $$(sel).forEach((el,i) => {

      const key = sel + '|' + i;

      if (edits[key] && typeof edits[key].text === 'string') el.textContent = edits[key].text;

    }));

  }

  function setInlineEditMode(on){

    inlineEditMode = !!on;

    const selectors = ['main h1','main h2','main h3','main h4','main p','main .ey'];

    selectors.forEach(sel => $$(sel).forEach((el,i) => {

      const key = sel + '|' + i;

      el.contentEditable = inlineEditMode ? 'true' : 'false';

      el.dataset.cmsInlineKey = key;

      el.classList.toggle('cms-inline-editable', inlineEditMode);

      if (inlineEditMode) {

        el.onblur = async () => {

          siteData.inlineEdits = siteData.inlineEdits || {};

          siteData.inlineEdits[key] = { text: el.innerText.trim() };

          const u = getUser();

          try {

            const r = await fetch('/api/admin/save', {

              method:'POST',

              headers:{'Content-Type':'application/json','X-Admin-Token':getToken(),'X-Admin-Email':u?.email || ''},

              body:JSON.stringify(siteData)

            });

            const j = await r.json();

            if (!r.ok || !j.ok) showToast(j.error || 'Không lưu được nội dung.');

            else showToast('Đã lưu nội dung trực tiếp.');

          } catch { showToast('Không thể kết nối máy chủ để lưu.'); }

        };

      } else {

        el.onblur = null;

      }

    }));

    if (inlineToolbar) {

      inlineToolbar.textContent = inlineEditMode ? '✓ Hoàn tất sửa trực tiếp' : '✎ Sửa trực tiếp trên trang';

      inlineToolbar.classList.toggle('active', inlineEditMode);

    }

    document.body.classList.toggle('cms-inline-mode', inlineEditMode);

  }

  function ensureInlineToolbar(){

    if (inlineToolbar) return;

    const style = document.createElement('style');

    style.textContent = `

      .cms-inline-editable{outline:2px dashed #1f6bff!important;outline-offset:4px;border-radius:4px;cursor:text}

      .cms-inline-editable:focus{outline:2px solid #10b981!important;background:rgba(31,107,255,.07)}

      .cms-inline-toolbar{position:fixed;right:18px;bottom:20px;z-index:90;padding:11px 17px;border-radius:99px;background:#1f6bff;color:#fff;font:600 13px "Be Vietnam Pro",sans-serif;box-shadow:0 10px 28px #07163a55}

      .cms-inline-toolbar.active{background:#059669}

    `;

    document.head.appendChild(style);

    inlineToolbar = document.createElement('button');

    inlineToolbar.type = 'button';

    inlineToolbar.className = 'cms-inline-toolbar';

    inlineToolbar.textContent = '✎ Sửa trực tiếp trên trang';

    inlineToolbar.onclick = () => setInlineEditMode(!inlineEditMode);

    document.body.appendChild(inlineToolbar);

  }



  /* 3. UI Nut Admin & Drawer */

  const fab = document.createElement('button');

  fab.type = 'button';

  fab.className = 'cms-fab';

  fab.id = 'cmsAdminBtn';

  fab.innerHTML = '🔑 <span>Admin</span>';

  document.body.appendChild(fab);



  const ov = document.createElement('div');

  ov.className = 'cms-ov';

  ov.id = 'cmsOverlay';

  ov.innerHTML = `

    <div class="cms-dw" role="dialog" aria-modal="true" aria-label="Quan tri noi dung">

      <div class="cms-hd">

        <h3>Quản trị Website (Admin)</h3>

        <div class="cms-hd-actions">
          <button type="button" class="cms-expand" id="cmsExpand">⛶ Toàn màn hình</button>
          <button type="button" class="cms-x" id="cmsClose" aria-label="Đóng">✕</button>
        </div>

      </div>

      <div class="cms-bd" id="cmsBody"></div>

      <div class="cms-ft" id="cmsFoot" style="display:none">

        <button type="button" class="cms-btn sec" id="cmsCancel">Đóng</button>

        <button type="button" class="cms-btn pri" id="cmsSave">💾 Lưu thay đổi lên Web</button>

      </div>

    </div>`;

  document.body.appendChild(ov);



  let activeTab = 'links';

  // Ban nhap chinh sua trong Drawer

  let draft = null;



  function cloneDraft(){

    draft = JSON.parse(JSON.stringify(siteData));

    draft.admins = arr(draft.admins);

    draft.config = draft.config || {};

    draft.hero = draft.hero || {};

    draft.customDownloads = arr(draft.customDownloads);

    draft.customSections = arr(draft.customSections);

    draft.customFaqs = arr(draft.customFaqs);

    draft.customGallery = arr(draft.customGallery);

  }



  async function refreshAdminStatus(){

    const u = getUser();

    const qs = u?.email ? ('?email=' + encodeURIComponent(u.email)) : '';

    try {

      const r = await fetch('/api/admin/status' + qs, {

        headers: { 'X-Admin-Token': getToken(), 'X-Admin-Email': u?.email || '' }

      });

      const j = await r.json();

      isAdmin = !!j.isAdmin;

    } catch {

      isAdmin = false;

    }

    fab.classList.toggle('active', isAdmin);

    fab.innerHTML = isAdmin ? '🛡️ <span>Admin: Đã bật</span>' : '🔑 <span>Kích hoạt Admin</span>';

    if (isAdmin) ensureInlineToolbar();

    else if (inlineToolbar) { setInlineEditMode(false); inlineToolbar.remove(); inlineToolbar = null; }

  }



  let editingGalleryIndex = -1;

  function renderDrawer(){

    const body = $('#cmsBody'), foot = $('#cmsFoot');

    const u = getUser();



    if (!u || !u.email) {

      foot.style.display = 'none';

      body.innerHTML = `

        <div class="cms-warn">

          <b>Bước 1:</b> Hãy đăng nhập tài khoản Google trước để hệ thống xác định tài khoản nào sẽ được cấp quyền Admin.

        </div>

        <button type="button" class="cms-btn pri" id="cmsOpenGoogle">Đăng nhập tài khoản Google</button>`;

      $('#cmsOpenGoogle').onclick = () => {

        closeAdminDrawer();

        if (typeof openAuthModal === 'function') openAuthModal(null);

      };

      return;

    }



    if (!isAdmin) {

      foot.style.display = 'none';

      body.innerHTML = `

        <div class="cms-card">

          <h4>Tài khoản Google đang đăng nhập</h4>

          <div style="font-size:13.5px"><b>${esc(u.name)}</b><br><span style="color:#56627f">${esc(u.email)}</span></div>

        </div>

        <form class="cms-card" id="cmsActForm">

          <h4>Kích hoạt quyền Admin</h4>

          <p style="font-size:13px;color:#56627f;margin:0">Nhập mã kích hoạt gồm <b>6 đến 15 chữ hoặc số</b> được cấu hình trong file <code>CHAY-WEB.bat</code> để cấp quyền Admin cho tài khoản Google này.</p>

          <label class="cms-lbl">

            Mã kích hoạt (6–15 chữ hoặc số)

            <input class="cms-in" id="cmsCodeInput" type="text" minlength="6" maxlength="15" pattern="[A-Za-z0-9]{6,15}" required placeholder="Ví dụ: MVP2026ADMIN" autocomplete="off">

          </label>

          <div id="cmsActErr" style="color:#b91c1c;font-size:12.5px"></div>

          <button type="submit" class="cms-btn pri">Kích hoạt quyền Admin</button>

        </form>`;



      $('#cmsActForm').onsubmit = async ev => {

        ev.preventDefault();

        const code = $('#cmsCodeInput').value.trim();

        const err = $('#cmsActErr');

        if (!/^[A-Za-z0-9]{6,15}$/.test(code)) {

          err.textContent = 'Mã phải gồm 6 đến 15 chữ cái hoặc số (không dấu cách).';

          return;

        }

        err.textContent = '';

        try {

          const r = await fetch('/api/admin/activate', {

            method: 'POST',

            headers: { 'Content-Type': 'application/json' },

            body: JSON.stringify({ code, email: u.email, name: u.name })

          });

          const j = await r.json();

          if (!r.ok || !j.ok) {

            err.textContent = j.error || 'Mã kích hoạt không đúng.';

            return;

          }

          localStorage.setItem(TOKEN_KEY, j.token || '');

          siteData = j.data || siteData;

          isAdmin = true;

          cloneDraft();

          await refreshAdminStatus();

          renderDrawer();

          showToast('Đã cấp quyền Admin cho ' + u.email);

        } catch {

          err.textContent = 'Không kết nối được server CHAY-WEB.bat.';

        }

      };

      return;

    }



    if (!draft) cloneDraft();

    foot.style.display = 'flex';



    let html = `

      <div class="cms-badge">

        <span>🛡️ Admin: <b>${esc(u.email)}</b></span>

        <button type="button" class="cms-btn del" id="cmsDeact">Tắt Admin</button>

      </div>

      <div class="cms-tabs">

        <button type="button" class="cms-tb ${activeTab==='links'?'on':''}" data-tab="links">Nội dung & Cài đặt</button>

        <button type="button" class="cms-tb ${activeTab==='files'?'on':''}" data-tab="files">File & Liên kết</button>

        <button type="button" class="cms-tb ${activeTab==='sections'?'on':''}" data-tab="sections">Mục bổ sung</button>

      </div>`;



    if (activeTab === 'links') {

      const c = draft.config, h = draft.hero;

      const defaultTerms = '1. Sử dụng dịch vụ\nNgười dùng cần cung cấp thông tin chính xác, tự chịu trách nhiệm về hoạt động trên tài khoản và không sử dụng website cho mục đích trái pháp luật.\n\n2. Nội dung do người dùng đăng tải\nBạn phải có quyền sử dụng đối với hình ảnh, video, liên kết và nội dung mình chia sẻ. Không đăng tải nội dung xâm phạm quyền riêng tư, bản quyền hoặc quyền lợi hợp pháp của người khác.\n\n3. Quyền quản lý nội dung\nQuản trị viên có thể cập nhật, ẩn hoặc xóa nội dung để duy trì hoạt động và an toàn của website.\n\n4. Giới hạn trách nhiệm\nNgười dùng cần tự sao lưu dữ liệu quan trọng và thận trọng khi mở liên kết bên ngoài.\n\n5. Cập nhật điều khoản\nĐiều khoản có thể được điều chỉnh khi website thay đổi.';

      const defaultPrivacy = '1. Thông tin được tiếp nhận\nWebsite có thể tiếp nhận thông tin tài khoản Google khi người dùng đăng nhập để xác thực.\n\n2. Mục đích sử dụng\nThông tin được dùng để xác thực người dùng, hỗ trợ tải xuống và phản hồi yêu cầu hỗ trợ.\n\n3. Lưu trữ và bảo vệ\nKhông chia sẻ thông tin cá nhân cho bên thứ ba nếu không có căn cứ phù hợp. Người dùng nên bảo vệ tài khoản và thiết bị của mình.\n\n4. Quyền của người dùng\nNgười dùng có thể yêu cầu hỗ trợ cập nhật hoặc xử lý thông tin liên quan đến tài khoản.\n\n5. Thay đổi chính sách\nChính sách có thể được cập nhật khi website thay đổi.';

      html += `

        <details class="cms-card" open>

          <summary>✏️ Nội dung đầu trang</summary>

          <div class="cms-card-in">

            <label class="cms-lbl">Tiêu đề chính<input class="cms-in" data-bind="hero.title" value="${esc(h.title || '')}" placeholder="Để trống = giữ mặc định"></label>

            <label class="cms-lbl">Dòng dẫn nổi bật<input class="cms-in" data-bind="hero.lead" value="${esc(h.lead || '')}"></label>

            <label class="cms-lbl">Mô tả<textarea class="cms-ta" data-bind="hero.desc">${esc(h.desc || '')}</textarea></label>

            <label class="cms-lbl">Slogan<input class="cms-in" data-bind="hero.slogan" value="${esc(h.slogan || '')}"></label>

          </div>

        </details>

        <details class="cms-card">

          <summary>⚙️ Thông tin ứng dụng & website</summary>

          <div class="cms-card-in">

            <label class="cms-lbl">Google OAuth Client ID<input class="cms-in" data-bind="config.googleClientId" value="${esc(c.googleClientId || '')}" placeholder="xxx.apps.googleusercontent.com"></label>

            <div class="cms-row2">

              <label class="cms-lbl">Email hỗ trợ<input class="cms-in" data-bind="config.email" value="${esc(c.email || '')}"></label>

              <label class="cms-lbl">Phiên bản<input class="cms-in" data-bind="config.version" value="${esc(c.version || '1.0.0')}"></label>

              <label class="cms-lbl">Dung lượng hiển thị<input class="cms-in" data-bind="config.size" value="${esc(c.size || '50 MB')}" placeholder="Ví dụ: 40 MB"></label>

              <label class="cms-lbl">Hệ điều hành<input class="cms-in" data-bind="config.os" value="${esc(c.os || 'Android 10+ / iOS 15+')}"></label>

            </div>

            <label class="cms-lbl">Ngày cập nhật<input class="cms-in" data-bind="config.updated" value="${esc(c.updated || '2026')}"></label>

            <label class="cms-lbl">URL ảnh QR Code<input class="cms-in" data-bind="config.qrImage" value="${esc(c.qrImage || '')}"></label>

          </div>

        </details>

        <details class="cms-card">

          <summary>📜 Điều khoản & Chính sách bảo mật</summary>

          <div class="cms-card-in">

            <p class="cms-hint">Đã có sẵn nội dung mẫu. Anh sửa trực tiếp nội dung bên dưới; mỗi đoạn cách nhau bằng một dòng trống.</p>

            <label class="cms-lbl">Điều khoản sử dụng<textarea class="cms-ta" rows="9" data-bind="config.termsText">${esc(c.termsText || defaultTerms)}</textarea></label>

            <label class="cms-lbl">Chính sách bảo mật<textarea class="cms-ta" rows="9" data-bind="config.privacyText">${esc(c.privacyText || defaultPrivacy)}</textarea></label>

          </div>

        </details>

        <details class="cms-card">

          <summary>🔗 Liên kết tải & mạng xã hội</summary>

          <div class="cms-card-in">

            <label class="cms-lbl">Link tải Android<input class="cms-in" data-bind="config.android" value="${esc(c.android || '')}" placeholder="https://... hoặc /uploads/..."></label>

            <label class="cms-lbl">Link tải iOS<input class="cms-in" data-bind="config.ios" value="${esc(c.ios || '')}"></label>

            <label class="cms-lbl">Link tài liệu giới thiệu<input class="cms-in" data-bind="config.guide" value="${esc(c.guide || '')}"></label>

            <div class="cms-row2">

              <label class="cms-lbl">Facebook<input class="cms-in" data-bind="config.facebook" value="${esc(c.facebook || '')}"></label>

              <label class="cms-lbl">Instagram<input class="cms-in" data-bind="config.instagram" value="${esc(c.instagram || '')}"></label>

              <label class="cms-lbl">YouTube<input class="cms-in" data-bind="config.youtube" value="${esc(c.youtube || '')}"></label>

              <label class="cms-lbl">TikTok<input class="cms-in" data-bind="config.tiktok" value="${esc(c.tiktok || '')}"></label>

            </div>

          </div>

        </details>

        <details class="cms-card">

          <summary>🔐 Bảo mật quyền Admin</summary>

          <div class="cms-card-in">

            <p class="cms-hint">Đổi mã kích hoạt Admin. Mã mới gồm 6–15 chữ cái hoặc chữ số; sau khi đổi, mã cũ mất hiệu lực.</p>

            <label class="cms-lbl">Mã kích hoạt mới<input class="cms-in" id="cmsNewAdminCode" minlength="6" maxlength="15" pattern="[A-Za-z0-9]{6,15}" placeholder="Nhập mã mới"></label>

            <button type="button" class="cms-btn pri" id="cmsChangeAdminCode">Đổi mã kích hoạt</button>

            <div id="cmsCodeChangeMsg" style="font-size:12.5px;color:#065f46"></div>

          </div>

        </details>`;

    } else if (activeTab === 'files') {

      html += `

        <details class="cms-card" open>

          <summary>📤 Upload file từ máy tính</summary>

          <div class="cms-card-in">

            <p class="cms-hint">Chọn APK, ZIP, PDF, ảnh, video hoặc loại tệp khác để đưa vào thư mục uploads/.</p>

            <input type="file" id="cmsUploadInput" class="cms-in">

            <div id="cmsUploadRes" style="font-size:12.5px;color:#065f46"></div>

          </div>

        </details>

        <details class="cms-card" open>

          <summary>➕ Thêm link / nút tải xuống</summary>

          <div class="cms-card-in">

          <label class="cms-lbl">Tên nút hiển thị<input class="cms-in" id="dlNewLabel" placeholder="Ví dụ: Tải bản Windows (.zip)"></label>

          <label class="cms-lbl">Đường dẫn tải (URL hoặc /uploads/...)<input class="cms-in" id="dlNewUrl" placeholder="https://... hoặc /uploads/ten-file.zip"></label>

          <button type="button" class="cms-btn pri" id="dlAddBtn">+ Thêm nút tải xuống</button>

          </div>

        </details>

        <details class="cms-card">

          <summary>📁 Danh sách link tải đã thêm (${draft.customDownloads.length})</summary>

          <div class="cms-card-in">

          ${draft.customDownloads.length ? draft.customDownloads.map((item, i) => `

            <div class="cms-list-item">

              <div style="overflow:hidden"><b>${esc(item.label)}</b><br><small style="color:#56627f">${esc(item.url)}</small></div>

              <button type="button" class="cms-btn del" data-del-dl="${i}">Xóa</button>

            </div>`).join('') : '<p style="font-size:13px;color:#56627f;margin:0">Chưa có nút tải thêm nào.</p>'}

          </div>

        </details>`;

    } else {

      html += `

        <div class="cms-card">

          <h4>Thêm phần nội dung mới (Section)</h4>

          <div class="cms-row2">

            <label class="cms-lbl">Nhãn nhỏ (Eyebrow)<input class="cms-in" id="secEye" placeholder="Ví dụ: Cập nhật mới"></label>

            <label class="cms-lbl">Nền khối

              <select class="cms-sel" id="secTheme">

                <option value="light">Sáng (Kính mờ)</option>

                <option value="sand">Kem ấm</option>

                <option value="dark">Xanh đậm</option>

              </select>

            </label>

          </div>

          <label class="cms-lbl">Tiêu đề phần<input class="cms-in" id="secTitle" placeholder="Ví dụ: Lộ trình phát triển 2026"></label>

          <label class="cms-lbl">Nội dung<textarea class="cms-ta" id="secBody" placeholder="Nhập nội dung muốn hiển thị trên web..."></textarea></label>

          <div class="cms-row2">

            <label class="cms-lbl">Tên nút bấm (tùy chọn)<input class="cms-in" id="secBtnText" placeholder="Ví dụ: Xem chi tiết"></label>

            <label class="cms-lbl">Link nút bấm<input class="cms-in" id="secBtnUrl" placeholder="https://... hoặc #download"></label>

          </div>

          <button type="button" class="cms-btn pri" id="secAddBtn">+ Thêm phần mới</button>

        </div>

        <div class="cms-card">

          <h4>Các phần đã thêm (${draft.customSections.length})</h4>

          ${draft.customSections.map((s,i)=>`

            <div class="cms-list-item">

              <div><b>${esc(s.title || '(Không tiêu đề)')}</b><br><small style="color:#56627f">${esc((s.body||'').slice(0,55))}</small></div>

              <button type="button" class="cms-btn del" data-del-sec="${i}">Xóa</button>

            </div>`).join('') || '<p style="font-size:13px;color:#56627f;margin:0">Chưa có phần nào.</p>'}

        </div>

        <div class="cms-card">

          <h4>Thêm câu hỏi FAQ</h4>

          <label class="cms-lbl">Câu hỏi<input class="cms-in" id="faqQ" placeholder="Nhập câu hỏi..."></label>

          <label class="cms-lbl">Trả lời<textarea class="cms-ta" id="faqA" placeholder="Nhập câu trả lời..."></textarea></label>

          <button type="button" class="cms-btn sec" id="faqAddBtn">+ Thêm FAQ</button>

          ${draft.customFaqs.map((q,i)=>`<div class="cms-list-item"><span>${esc(q.q)}</span><button type="button" class="cms-btn del" data-del-faq="${i}">Xóa</button></div>`).join('')}

        </div>

        <div class="cms-card">

          <h4>Thêm / sửa ảnh trong Không gian kỷ niệm</h4>

          <div class="cms-row2">

            <label class="cms-lbl">Tiêu đề<input class="cms-in" id="galT" placeholder="Ví dụ: Chuyến đi Đà Lạt"></label>

            <label class="cms-lbl">Chú thích<input class="cms-in" id="galC" placeholder="Mô tả ngắn..."></label>

          </div>

          <label class="cms-lbl">URL ảnh (hoặc /uploads/...)<input class="cms-in" id="galI" placeholder="https://..."></label>
          <label class="cms-lbl">Hoặc tải ảnh mới lên<input class="cms-in" id="galImageFile" type="file" accept="image/*"></label>
          <p class="cms-hint" id="galUploadStatus">Chọn ảnh để tải lên máy chủ, URL sẽ tự điền vào ô phía trên.</p>
          <div class="cms-row2">
            <button type="button" class="cms-btn sec" id="galAddBtn">${editingGalleryIndex >= 0 ? 'Cập nhật ảnh' : '+ Thêm vào thư viện'}</button>
            ${editingGalleryIndex >= 0 ? '<button type="button" class="cms-btn sec" id="galEditCancel">Hủy sửa</button>' : ''}
          </div>

          ${draft.customGallery.map((g,i)=>`<div class="cms-list-item"><div style="display:flex;align-items:center;gap:10px;min-width:0"><img src="${esc(safeUrl(g.image) || '')}" alt="" style="width:48px;height:42px;object-fit:cover;border-radius:8px;background:#e8edf7"><span>${esc(g.title)}</span></div><div style="display:flex;gap:6px"><button type="button" class="cms-btn sec" data-edit-gal="${i}">Sửa / thay ảnh</button><button type="button" class="cms-btn del" data-del-gal="${i}">Xóa</button></div></div>`).join('')}

        </div>

        <div class="cms-card">

          <h4>Tài khoản Google đang có quyền Admin (${draft.admins.length})</h4>

          ${draft.admins.map((em,i)=>`<div class="cms-list-item"><span>${esc(em)}</span><button type="button" class="cms-btn del" data-del-adm="${i}">Thu hồi</button></div>`).join('')}

        </div>`;

    }



    body.innerHTML = html;



    const changeCodeBtn = $('#cmsChangeAdminCode');

    if (changeCodeBtn) changeCodeBtn.onclick = async () => {

      const newCode = ($('#cmsNewAdminCode')?.value || '').trim();

      const msg = $('#cmsCodeChangeMsg');

      if (!/^[A-Za-z0-9]{6,15}$/.test(newCode)) {

        if (msg) { msg.style.color = '#b91c1c'; msg.textContent = 'Mã phải có 6–15 chữ cái hoặc chữ số.'; }

        return;

      }

      try {

        const r = await fetch('/api/admin/code', {

          method: 'POST',

          headers: { 'Content-Type': 'application/json', 'X-Admin-Token': getToken(), 'X-Admin-Email': u.email },

          body: JSON.stringify({ code: newCode })

        });

        const j = await r.json();

        if (!r.ok || !j.ok) throw new Error(j.error || 'Không thể đổi mã.');

        if (msg) { msg.style.color = '#065f46'; msg.textContent = 'Đã đổi mã kích hoạt. Hãy lưu lại mã mới ở nơi an toàn.'; }

        $('#cmsNewAdminCode').value = '';

        showToast('Đã cập nhật mã kích hoạt Admin.');

      } catch (e) {

        if (msg) { msg.style.color = '#b91c1c'; msg.textContent = e.message || 'Lỗi kết nối.'; }

      }

    };



    // Bind input changes

    body.querySelectorAll('[data-bind]').forEach(el => {

      el.oninput = () => {

        const [grp, key] = el.dataset.bind.split('.');

        draft[grp][key] = el.value;

      };

    });



    body.querySelectorAll('[data-tab]').forEach(b => {

      b.onclick = () => { activeTab = b.dataset.tab; renderDrawer(); };

    });



    const deact = $('#cmsDeact');

    if (deact) deact.onclick = () => {

      localStorage.removeItem(TOKEN_KEY);

      isAdmin = false;

      const idx = draft.admins.findIndex(x => x.toLowerCase() === u.email.toLowerCase());

      if (idx > -1) draft.admins.splice(idx, 1);

      saveDraftToServer(true);

    };



    // Upload file

    const upIn = $('#cmsUploadInput');

    if (upIn) upIn.onchange = async () => {

      const file = upIn.files?.[0];

      if (!file) return;

      if (file.size > 40 * 1024 * 1024) return showToast('File quá lớn (tối đa 40MB qua trình duyệt).');

      const resBox = $('#cmsUploadRes');

      resBox.textContent = 'Đang tải lên...';

      const reader = new FileReader();

      reader.onload = async () => {

        try {

          const b64 = String(reader.result).split(',')[1];

          const r = await fetch('/api/admin/upload', {

            method: 'POST',

            headers: { 'Content-Type': 'application/json', 'X-Admin-Token': getToken(), 'X-Admin-Email': u.email },

            body: JSON.stringify({ filename: file.name, base64: b64 })

          });

          const j = await r.json();

          if (r.ok && j.url) {

            resBox.textContent = 'Đã upload thành công: ' + j.url;

            if ($('#dlNewUrl')) $('#dlNewUrl').value = j.url;

            if ($('#dlNewLabel') && !$('#dlNewLabel').value) $('#dlNewLabel').value = 'Tải ' + file.name;

          } else {

            resBox.textContent = j.error || 'Upload thất bại.';

          }

        } catch {

          resBox.textContent = 'Lỗi kết nối khi upload.';

        }

      };

      reader.readAsDataURL(file);

    };



    const addDl = $('#dlAddBtn');

    if (addDl) addDl.onclick = () => {

      const label = $('#dlNewLabel').value.trim(), url = $('#dlNewUrl').value.trim();

      if (!label || !url) return showToast('Hãy nhập đủ tên nút và đường dẫn.');

      draft.customDownloads.push({ id: Date.now(), label, url });

      renderDrawer();

    };



    const addSec = $('#secAddBtn');

    if (addSec) addSec.onclick = () => {

      const title = $('#secTitle').value.trim(), bodyTxt = $('#secBody').value.trim();

      if (!title && !bodyTxt) return showToast('Hãy nhập tiêu đề hoặc nội dung.');

      draft.customSections.push({

        id: Date.now(),

        eyebrow: $('#secEye').value.trim(),

        theme: $('#secTheme').value,

        title, body: bodyTxt,

        btnText: $('#secBtnText').value.trim(),

        btnUrl: $('#secBtnUrl').value.trim()

      });

      renderDrawer();

    };



    const addFaq = $('#faqAddBtn');

    if (addFaq) addFaq.onclick = () => {

      const q = $('#faqQ').value.trim(), a = $('#faqA').value.trim();

      if (!q || !a) return showToast('Hãy nhập đủ câu hỏi và câu trả lời.');

      draft.customFaqs.push({ q, a });

      renderDrawer();

    };



    const addGal = $('#galAddBtn');

    if (addGal) addGal.onclick = () => {

      const title = $('#galT').value.trim();
      const caption = $('#galC').value.trim();
      const image = $('#galI').value.trim();
      if (!title) return showToast('Hãy nhập tiêu đề ảnh.');
      if (!image) return showToast('Hãy nhập URL ảnh hoặc tải ảnh mới lên.');
      if (editingGalleryIndex >= 0 && draft.customGallery[editingGalleryIndex]) {
        draft.customGallery[editingGalleryIndex] = { ...draft.customGallery[editingGalleryIndex], title, caption, image };
        editingGalleryIndex = -1;
        showToast('Đã cập nhật ảnh. Nhấn Lưu thay đổi lên Web để áp dụng.');
      } else {
        draft.customGallery.push({ title, caption, image });
      }
      renderDrawer();

    };

    const galFile = $('#galImageFile');
    if (galFile) galFile.onchange = async () => {
      const file = galFile.files?.[0];
      if (!file) return;
      if (!file.type.startsWith('image/')) { showToast('Vui lòng chọn tệp hình ảnh.'); galFile.value = ''; return; }
      if (file.size > 40 * 1024 * 1024) { showToast('Ảnh quá lớn (tối đa 40MB).'); galFile.value = ''; return; }
      const status = $('#galUploadStatus');
      if (status) status.textContent = 'Đang tải ảnh lên...';
      const reader = new FileReader();
      reader.onload = async () => {
        try {
          const base64 = String(reader.result).split(',')[1];
          const r = await fetch('/api/admin/upload', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', 'X-Admin-Token': getToken(), 'X-Admin-Email': u.email },
            body: JSON.stringify({ filename: file.name, base64 })
          });
          const j = await r.json();
          if (!r.ok || !j.url) throw new Error(j.error || 'Upload thất bại.');
          $('#galI').value = j.url;
          if (status) status.textContent = 'Đã tải ảnh lên. URL ảnh đã được điền tự động.';
        } catch (err) {
          if (status) status.textContent = err.message || 'Không thể tải ảnh lên.';
        }
      };
      reader.onerror = () => { if (status) status.textContent = 'Không đọc được tệp ảnh.'; };
      reader.readAsDataURL(file);
    };

    body.querySelectorAll('[data-edit-gal]').forEach(b => b.onclick = () => {
      const i = Number(b.dataset.editGal), g = draft.customGallery[i];
      if (!g) return;
      editingGalleryIndex = i;
      renderDrawer();
      $('#galT').value = g.title || '';
      $('#galC').value = g.caption || '';
      $('#galI').value = g.image || '';
      $('#galT').scrollIntoView({ behavior: 'smooth', block: 'center' });
    });
    const cancelGalEdit = $('#galEditCancel');
    if (cancelGalEdit) cancelGalEdit.onclick = () => { editingGalleryIndex = -1; renderDrawer(); };



    body.querySelectorAll('[data-del-dl]').forEach(b => b.onclick = () => { draft.customDownloads.splice(+b.dataset.delDl,1); renderDrawer(); });

    body.querySelectorAll('[data-del-sec]').forEach(b => b.onclick = () => { draft.customSections.splice(+b.dataset.delSec,1); renderDrawer(); });

    body.querySelectorAll('[data-del-faq]').forEach(b => b.onclick = () => { draft.customFaqs.splice(+b.dataset.delFaq,1); renderDrawer(); });

    body.querySelectorAll('[data-del-gal]').forEach(b => b.onclick = () => { draft.customGallery.splice(+b.dataset.delGal,1); renderDrawer(); });

    body.querySelectorAll('[data-del-adm]').forEach(b => b.onclick = () => { draft.admins.splice(+b.dataset.delAdm,1); renderDrawer(); });

  }



  async function saveDraftToServer(turningOff){

    const u = getUser();

    try {

      const r = await fetch('/api/admin/save', {

        method: 'POST',

        headers: {

          'Content-Type': 'application/json',

          'X-Admin-Token': getToken(),

          'X-Admin-Email': u?.email || ''

        },

        body: JSON.stringify(draft)

      });

      const j = await r.json();

      if (!r.ok || !j.ok) return showToast(j.error || 'Lưu thất bại.');

      applySiteData(j.data);

      await refreshAdminStatus();

      if (turningOff) {

        renderDrawer();

        showToast('Đã tắt quyền Admin cho tài khoản này.');

      } else {

        showToast('Đã lưu thay đổi vào site-data.json và cập nhật web!');

      }

    } catch {

      showToast('Không thể lưu dữ liệu lên server.');

    }

  }



  // Khoa cuon nen khi mo Admin va khoi phuc dung trang thai ban dau khi dong.
  let cmsPageScrollY = 0;
  let cmsPageLocked = false;
  let cmsSavedScrollStyles = null;

  function lockPageScroll() {
    if (cmsPageLocked) return;
    cmsPageScrollY = window.scrollY || window.pageYOffset || document.documentElement.scrollTop || 0;
    cmsSavedScrollStyles = {
      htmlOverflow: document.documentElement.style.overflow,
      bodyPosition: document.body.style.position,
      bodyTop: document.body.style.top,
      bodyLeft: document.body.style.left,
      bodyRight: document.body.style.right,
      bodyWidth: document.body.style.width,
      bodyOverflow: document.body.style.overflow
    };
    cmsPageLocked = true;
    document.documentElement.style.overflow = 'hidden';
    document.body.style.position = 'fixed';
    document.body.style.top = `-${cmsPageScrollY}px`;
    document.body.style.left = '0';
    document.body.style.right = '0';
    document.body.style.width = '100%';
    document.body.style.overflow = 'hidden';
  }

  function unlockPageScroll() {
    if (!cmsPageLocked) return;
    cmsPageLocked = false;
    const saved = cmsSavedScrollStyles || {};
    document.documentElement.style.overflow = saved.htmlOverflow || '';
    document.body.style.position = saved.bodyPosition || '';
    document.body.style.top = saved.bodyTop || '';
    document.body.style.left = saved.bodyLeft || '';
    document.body.style.right = saved.bodyRight || '';
    document.body.style.width = saved.bodyWidth || '';
    document.body.style.overflow = saved.bodyOverflow || '';
    cmsSavedScrollStyles = null;

    // Doi mot frame de bo position:fixed truoc khi dat lai vi tri cuon.
    const restoreY = cmsPageScrollY;
    requestAnimationFrame(() => requestAnimationFrame(() => {
      window.scrollTo(0, restoreY);
      document.documentElement.scrollTop = restoreY;
      document.body.scrollTop = restoreY;
    }));
  }

  function closeAdminDrawer() {
    ov.classList.remove('on');
    ov.classList.remove('wide-mode');
    if (cmsDialog) cmsDialog.classList.remove('wide');
    if (cmsExpandBtn) cmsExpandBtn.textContent = '⛶ Toàn màn hình';
    unlockPageScroll();
  }

  function openAdminDrawer() {
    lockPageScroll();
    ov.classList.add('on');
    const scrollBody = $('#cmsBody');
    if (scrollBody) scrollBody.scrollTop = 0;
  }

  $('#cmsClose').onclick = closeAdminDrawer;

  $('#cmsCancel').onclick = closeAdminDrawer;
  const cmsDialog = ov.querySelector('.cms-dw');
  const cmsExpandBtn = $('#cmsExpand');
  if (cmsExpandBtn) cmsExpandBtn.onclick = () => {
    const expanded = cmsDialog.classList.toggle('wide');
    ov.classList.toggle('wide-mode', expanded);
    cmsExpandBtn.textContent = expanded ? '↙ Thu nhỏ' : '⛶ Toàn màn hình';
    const body = $('#cmsBody');
    if (body) body.style.overflowY = 'auto';
  };
  const cmsBodyEl = $('#cmsBody');
  cmsBodyEl.addEventListener('wheel', e => {
    // Chi cuon trong noi dung Admin; khong de wheel truyen ra trang nen.
    e.stopPropagation();
    const atTop = cmsBodyEl.scrollTop <= 0 && e.deltaY < 0;
    const atBottom = cmsBodyEl.scrollTop + cmsBodyEl.clientHeight >= cmsBodyEl.scrollHeight - 1 && e.deltaY > 0;
    if (atTop || atBottom) e.preventDefault();
  }, { passive: false });
  cmsBodyEl.addEventListener('touchmove', e => e.stopPropagation(), { passive: true });
  ov.addEventListener('wheel', e => { if (!e.target.closest('.cms-bd')) e.preventDefault(); }, { passive: false });
  ov.addEventListener('touchmove', e => { if (!e.target.closest('.cms-bd')) e.preventDefault(); }, { passive: false });

  ov.onclick = e => { if (e.target === ov) closeAdminDrawer(); };

  document.addEventListener('keydown', e => {

    if (e.key === 'Escape' && ov.classList.contains('on')) closeAdminDrawer();

  });


  fab.onclick = async () => {

    await refreshAdminStatus();

    if (isAdmin) cloneDraft();

    renderDrawer();

    openAdminDrawer();

  };

  $('#cmsSave').onclick = () => saveDraftToServer(false);

  ov.onclick = e => { if (e.target === ov) closeAdminDrawer(); };



  // Tu dong dong bo khi nguoi dung dang nhap/dang xuat Google tren trang

  window.addEventListener('storage', refreshAdminStatus);

  const origSetItem = Storage.prototype.setItem;

  Storage.prototype.setItem = function(k, v){

    origSetItem.apply(this, arguments);

    if (this === localStorage && k === USER_KEY) setTimeout(refreshAdminStatus, 60);

  };

  const origRemoveItem = Storage.prototype.removeItem;

  Storage.prototype.removeItem = function(k){

    origRemoveItem.apply(this, arguments);

    if (this === localStorage && k === USER_KEY) setTimeout(refreshAdminStatus, 60);

  };



  /* 4. Khoi dong */

  (async function init(){

    try {

      const r = await fetch('/api/data');

      if (r.ok) applySiteData(await r.json());

    } catch {}

    await refreshAdminStatus();

  })();

})();

'@



# Co dinh cong 5500, dung dung ten localhost theo yeu cau.

$url = 'http://localhost:5500/'

$server = New-Object System.Net.HttpListener

$server.Prefixes.Add($url)

try {

  $server.Start()

} catch {

  $lastError = $_.Exception.Message

  try { $server.Close() } catch {}

  Write-Host ''

  Write-Host 'KHONG KHOI DONG DUOC TAI CONG 5500:' -ForegroundColor Red

  Write-Host $lastError -ForegroundColor Yellow

  Write-Host ''

  Write-Host 'Hay dong cac cua so CHAY-WEB.bat cu dang mo.'

  Write-Host 'Neu van loi, mo CMD bang quyen Administrator va chay:'

  Write-Host 'netstat -ano | findstr :5500'

  Write-Host 'Sau do gui em ket qua de xac dinh tien trinh dang chiem cong.'

  Read-Host 'Nhan Enter de dong'

  return

}



Write-Host "Web dang chay tai $url - dong cua so nay de tat."

Write-Host "Ma kich hoat Admin (6-15 chu/so): $adminCode"

Start-Process $url



$mime = @{

  '.html' = 'text/html; charset=utf-8'

  '.htm'  = 'text/html; charset=utf-8'

  '.js'   = 'text/javascript; charset=utf-8'

  '.css'  = 'text/css; charset=utf-8'

  '.json' = 'application/json; charset=utf-8'

  '.png'  = 'image/png'

  '.jpg'  = 'image/jpeg'

  '.jpeg' = 'image/jpeg'

  '.webp' = 'image/webp'

  '.gif'  = 'image/gif'

  '.svg'  = 'image/svg+xml'

  '.txt'  = 'text/plain; charset=utf-8'

  '.pdf'  = 'application/pdf'

  '.zip'  = 'application/zip'

  '.apk'  = 'application/vnd.android.package-archive'

}



while ($server.IsListening) {

  $ctx = $server.GetContext()

  try {

    $req = $ctx.Request

    $res = $ctx.Response

    $res.Headers.Add('Referrer-Policy', 'no-referrer-when-downgrade')

    $rel = [Uri]::UnescapeDataString($req.Url.AbsolutePath).TrimStart('/')

    if (-not $rel) { $rel = 'index.html' }



    # === API & CMS BRIDGE ===

    if ($rel -eq '__cms.js') {

      $bytes = [Text.Encoding]::UTF8.GetBytes($cmsScript)

      $res.ContentType = 'text/javascript; charset=utf-8'

      $res.OutputStream.Write($bytes, 0, $bytes.Length)

    }

    elseif ($rel -eq 'api/data' -and $req.HttpMethod -eq 'GET') {

      Send-Json $res $script:siteData

    }

    elseif ($rel -eq 'api/admin/status' -and $req.HttpMethod -eq 'GET') {

      $qEmail = $req.QueryString['email']

      $ok = Test-IsAdmin $req $qEmail

      Send-Json $res @{ isAdmin = $ok }

    }

    elseif ($rel -eq 'api/admin/activate' -and $req.HttpMethod -eq 'POST') {

      $body = Read-JsonBody $req

      $code = if ($body -and $body.code) { $body.code.ToString().Trim() } else { '' }

      $email = if ($body -and $body.email) { $body.email.ToString().Trim() } else { '' }



      if (-not $email -or $email -notmatch '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$') {

        Send-Json $res @{ ok = $false; error = 'Tai khoan Google khong hop le.' } 400

      }

      elseif ($code -notmatch '^[A-Za-z0-9]{6,15}$') {

        Send-Json $res @{ ok = $false; error = 'Ma kich hoat phai gom 6-15 chu hoac so.' } 400

      }

      elseif ($code -cne $adminCode) {

        Send-Json $res @{ ok = $false; error = 'Ma kich hoat khong chinh xac.' } 403

      }

      else {

        $tok = [Guid]::NewGuid().ToString('N')

        $script:adminTokens[$tok] = $email

        $admins = @($script:siteData.admins)

        if (-not ($admins | Where-Object { $_.ToString().ToLower() -eq $email.ToLower() })) {

          $admins += $email

          $script:siteData.admins = $admins

          Save-SiteData $script:siteData

        }

        Send-Json $res @{ ok = $true; token = $tok; data = $script:siteData }

      }

    }

    elseif ($rel -eq 'api/admin/code' -and $req.HttpMethod -eq 'POST') {

      if (-not (Test-IsAdmin $req)) {

        Send-Json $res @{ ok = $false; error = 'Ban khong co quyen Admin.' } 403

      } else {

        $body = Read-JsonBody $req

        $newCode = if ($body -and $body.code) { $body.code.ToString().Trim() } else { '' }

        if ($newCode -notmatch '^[A-Za-z0-9]{6,15}$') {

          Send-Json $res @{ ok = $false; error = 'Ma moi phai gom 6-15 chu hoac so.' } 400

        } else {

          $script:adminCode = $newCode

          [IO.File]::WriteAllText($adminCodeFile, $newCode, [Text.UTF8Encoding]::new($false))

          Send-Json $res @{ ok = $true }

        }

      }

    }

    elseif ($rel -eq 'api/admin/save' -and $req.HttpMethod -eq 'POST') {

      if (-not (Test-IsAdmin $req)) {

        Send-Json $res @{ ok = $false; error = 'Ban khong co quyen Admin.' } 403

      } else {

        $body = Read-JsonBody $req

        if ($body) {

          $script:siteData = $body

          Save-SiteData $script:siteData

          Send-Json $res @{ ok = $true; data = $script:siteData }

        } else {

          Send-Json $res @{ ok = $false; error = 'Du lieu trong.' } 400

        }

      }

    }

    elseif ($rel -eq 'api/admin/upload' -and $req.HttpMethod -eq 'POST') {

      if (-not (Test-IsAdmin $req)) {

        Send-Json $res @{ ok = $false; error = 'Ban khong co quyen Admin.' } 403

      } else {

        $body = Read-JsonBody $req

        $rawName = if ($body -and $body.filename) { [IO.Path]::GetFileName($body.filename.ToString()) } else { 'file.bin' }

        $safeName = ($rawName -replace '[^A-Za-z0-9._-]', '_')

        if (-not $safeName) { $safeName = 'upload.bin' }

        [IO.Directory]::CreateDirectory($uploadDir) | Out-Null

        $dest = Join-Path $uploadDir $safeName

        $fileBytes = [Convert]::FromBase64String($body.base64.ToString())

        [IO.File]::WriteAllBytes($dest, $fileBytes)

        Send-Json $res @{ ok = $true; url = "/uploads/$safeName" }

      }

    }

    # === PHUC VU FILE TINH ===

    else {

      $path = [IO.Path]::GetFullPath((Join-Path $root $rel))

      $blocked = @('.bat','.cmd','.ps1') -contains [IO.Path]::GetExtension($path).ToLower()

      if ($path -ieq $dataFile -or $path -ieq $adminCodeFile) { $blocked = $true }

      if (-not $blocked -and $path.StartsWith($root) -and (Test-Path -LiteralPath $path -PathType Leaf)) {

        $bytes = [IO.File]::ReadAllBytes($path)

        $ext = [IO.Path]::GetExtension($path).ToLower()

        $type = $mime[$ext]

        if ($type) { $res.ContentType = $type }



        # Tu dong tiem script Admin + CMS vao file HTML

        if ($ext -eq '.html' -or $ext -eq '.htm') {

          $html = [Text.Encoding]::UTF8.GetString($bytes)

          if ($html -notmatch '/__cms\.js') {

            $tag = '<script src="/__cms.js" defer></script>'

            if ($html -match '(?i)</body>') {

              $html = [regex]::Replace($html, '(?i)</body>', "$tag</body>", 1)

            } else {

              $html += $tag

            }

            $bytes = [Text.Encoding]::UTF8.GetBytes($html)

          }

        }

        $res.OutputStream.Write($bytes, 0, $bytes.Length)

      } else {

        $res.StatusCode = 404

      }

    }

  } catch {

    Write-Host ('Loi xu ly yeu cau: ' + $_.Exception.Message) -ForegroundColor Yellow

    try { $ctx.Response.StatusCode = 500 } catch {}

  } finally {

    try { $ctx.Response.Close() } catch {}

  }

}