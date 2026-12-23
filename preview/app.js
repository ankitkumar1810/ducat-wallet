(() => {
  'use strict';

  const MAX_FILES = 10;
  const MAX_FILE_BYTES = 50 * 1024 * 1024; // 50 MB
  const PIN_LENGTH = 6;
  const MAX_PIN_ATTEMPTS = 5;
  const LOCKOUT_SECONDS = 30;
  const ALLOWED_EXT = ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'pdf'];

  const CATEGORIES = [
    { id: 'studentId', label: 'ID Card', shortLabel: 'ID Card', icon: '🪪', color: '#1D4ED8', soft: '#DBEAFE' },
    { id: 'aadhaar', label: 'Aadhaar Card', shortLabel: 'Aadhaar', icon: '🆔', color: '#0F766E', soft: '#CCFBF1' },
    { id: 'pan', label: 'PAN Card', shortLabel: 'PAN Card', icon: '💳', color: '#7C3AED', soft: '#EDE9FE' },
    { id: 'drivingLicense', label: 'Driving License', shortLabel: 'Driving Lic.', icon: '🚗', color: '#B45309', soft: '#FEF3C7' },
    { id: 'other', label: 'Other', shortLabel: 'Other', icon: '📄', color: '#475569', soft: '#E2E8F0' },
  ];

  const catMap = Object.fromEntries(CATEGORIES.map((c) => [c.id, c]));

  // IndexedDB wrapper (100% local free storage inside the app/browser)
  const DB_NAME = 'DucatWalletPreviewDB';
  const STORE_NAME = 'documents';
  let dbInstance = null;

  function openDb() {
    if (dbInstance) return Promise.resolve(dbInstance);
    return new Promise((resolve, reject) => {
      const req = indexedDB.open(DB_NAME, 1);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(STORE_NAME)) {
          db.createObjectStore(STORE_NAME, { keyPath: 'id' });
        }
      };
      req.onsuccess = () => {
        dbInstance = req.result;
        resolve(dbInstance);
      };
      req.onerror = () => reject(req.error);
    });
  }

  async function dbGetAll() {
    const db = await openDb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readonly');
      const req = tx.objectStore(STORE_NAME).getAll();
      req.onsuccess = () => {
        const list = req.result || [];
        list.sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
        resolve(list);
      };
      req.onerror = () => reject(req.error);
    });
  }

  async function dbPut(record) {
    const db = await openDb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      tx.objectStore(STORE_NAME).put(record);
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  }

  async function dbDelete(id) {
    const db = await openDb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      tx.objectStore(STORE_NAME).delete(id);
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  }

  async function dbClear() {
    const db = await openDb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      tx.objectStore(STORE_NAME).clear();
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  }

  // PIN Storage (salted multi-round SHA-256)
  const LS_PIN_HASH = 'dw_pin_hash';
  const LS_PIN_SALT = 'dw_pin_salt';
  const LS_FAILED = 'dw_pin_failed';
  const LS_LOCKOUT = 'dw_pin_lockout';
  const LS_AUTOLOCK = 'dw_autolock';

  async function sha256Hex(str) {
    const buf = new TextEncoder().encode(str);
    const hashBuf = await crypto.subtle.digest('SHA-256', buf);
    return Array.from(new Uint8Array(hashBuf))
      .map((b) => b.toString(16).padStart(2, '0'))
      .join('');
  }

  async function hashPin(pin, salt) {
    let digest = await sha256Hex(`${salt}:${pin}`);
    for (let i = 0; i < 64; i++) {
      digest = await sha256Hex(`${salt}:${digest}:${pin}`);
    }
    return digest;
  }

  function randomSaltHex(len = 16) {
    const bytes = new Uint8Array(len);
    crypto.getRandomValues(bytes);
    return Array.from(bytes).map((b) => b.toString(16).padStart(2, '0')).join('');
  }

  function hasPin() {
    return Boolean(localStorage.getItem(LS_PIN_HASH) && localStorage.getItem(LS_PIN_SALT));
  }

  async function saveNewPin(pin) {
    const salt = randomSaltHex();
    const hash = await hashPin(pin, salt);
    localStorage.setItem(LS_PIN_SALT, salt);
    localStorage.setItem(LS_PIN_HASH, hash);
    localStorage.removeItem(LS_FAILED);
    localStorage.removeItem(LS_LOCKOUT);
  }

  function getLockoutLeft() {
    const until = Number(localStorage.getItem(LS_LOCKOUT) || 0);
    if (!until) return 0;
    const diff = until - Date.now();
    if (diff <= 0) {
      localStorage.removeItem(LS_LOCKOUT);
      return 0;
    }
    return Math.ceil(diff / 1000);
  }

  async function verifyPin(pin) {
    const lockLeft = getLockoutLeft();
    if (lockLeft > 0) return { success: false, remaining: 0, lockout: lockLeft };

    const salt = localStorage.getItem(LS_PIN_SALT);
    const stored = localStorage.getItem(LS_PIN_HASH);
    const candidate = await hashPin(pin, salt || '');
    if (stored && candidate === stored) {
      localStorage.removeItem(LS_FAILED);
      localStorage.removeItem(LS_LOCKOUT);
      return { success: true, remaining: MAX_PIN_ATTEMPTS, lockout: 0 };
    }

    const attempts = Number(localStorage.getItem(LS_FAILED) || 0) + 1;
    if (attempts >= MAX_PIN_ATTEMPTS) {
      localStorage.setItem(LS_FAILED, '0');
      localStorage.setItem(LS_LOCKOUT, String(Date.now() + LOCKOUT_SECONDS * 1000));
      return { success: false, remaining: 0, lockout: LOCKOUT_SECONDS };
    }
    localStorage.setItem(LS_FAILED, String(attempts));
    return { success: false, remaining: MAX_PIN_ATTEMPTS - attempts, lockout: 0 };
  }

  // Formatters
  function formatBytes(bytes) {
    if (bytes < 1024) return `${bytes} B`;
    const kb = bytes / 1024;
    if (kb < 1024) return `${kb.toFixed(kb < 10 ? 1 : 0)} KB`;
    const mb = kb / 1024;
    return `${mb.toFixed(mb < 10 ? 2 : 1)} MB`;
  }

  function formatDate(iso) {
    const d = new Date(iso);
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return `${String(d.getDate()).padStart(2, '0')} ${months[d.getMonth()]} ${d.getFullYear()}`;
  }

  function getExt(name) {
    const idx = name.lastIndexOf('.');
    return idx === -1 ? '' : name.slice(idx + 1).toLowerCase();
  }

  // App state
  let documents = [];
  let selectedFilter = null;
  let pinMode = 'setup'; // setup | unlock | change
  let pinStep = 'enterNew'; // verifyCurrent | enterNew | confirmNew | unlock
  let pinInput = '';
  let pinFirstNew = '';
  let pinLockTimer = null;
  let activeDoc = null;
  let activeObjectUrl = null;
  let zoomLevel = 1;
  let externalPickerActive = false;
  let sheetCategory = 'studentId';
  let sheetTitleEdited = false;
  let pickedBlob = null;
  let pickedName = '';
  let pickedExt = '';
  let pickedValid = false;

  const $ = (id) => document.getElementById(id);

  function showScreen(id) {
    document.querySelectorAll('.screen').forEach((s) => s.classList.remove('active'));
    $(id).classList.add('active');
  }

  let toastTimer = null;
  function showToast(msg) {
    const el = $('toast');
    el.textContent = msg;
    el.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove('show'), 2500);
  }

  function showDialog({ title, message, confirmText = 'OK', danger = false, inputValue = null }) {
    return new Promise((resolve) => {
      $('dialog-title').textContent = title;
      $('dialog-message').textContent = message || '';
      const input = $('dialog-input');
      if (inputValue !== null) {
        input.style.display = 'block';
        input.value = inputValue;
      } else {
        input.style.display = 'none';
      }
      const okBtn = $('dialog-confirm');
      okBtn.textContent = confirmText;
      okBtn.classList.toggle('danger', danger);
      $('dialog-backdrop').classList.add('open');
      if (inputValue !== null) setTimeout(() => input.focus(), 50);

      const cleanup = (val) => {
        $('dialog-backdrop').classList.remove('open');
        okBtn.onclick = null;
        $('dialog-cancel').onclick = null;
        resolve(val);
      };
      okBtn.onclick = () => cleanup(inputValue !== null ? input.value.trim() : true);
      $('dialog-cancel').onclick = () => cleanup(inputValue !== null ? null : false);
    });
  }

  // PIN UI
  function openPinScreen(mode) {
    pinMode = mode;
    pinInput = '';
    pinFirstNew = '';
    clearInterval(pinLockTimer);
    $('pin-topbar').style.display = mode === 'change' ? 'flex' : 'none';
    $('pin-forgot-btn').style.display = mode === 'unlock' ? 'inline-block' : 'none';
    if (mode === 'setup') pinStep = 'enterNew';
    else if (mode === 'unlock') pinStep = 'unlock';
    else pinStep = 'verifyCurrent';
    renderPinHeader();
    renderPinDots(false);
    $('pin-error').textContent = '';

    const lockLeft = mode !== 'setup' ? getLockoutLeft() : 0;
    if (lockLeft > 0) startLockout(lockLeft);

    showScreen('screen-pin');
  }

  function renderPinHeader() {
    const map = {
      verifyCurrent: ['Enter Current PIN', 'Apna purana 6-digit PIN enter karein'],
      enterNew: [pinMode === 'change' ? 'Set New 6-Digit PIN' : 'Create Your 6-Digit PIN', 'Student documents protect karne ke liye 6-digit PIN banayein'],
      confirmNew: ['Confirm 6-Digit PIN', 'Same 6-digit PIN dubara enter karein'],
      unlock: ['Unlock Ducat Wallet', 'Apne saved documents dekhne ke liye PIN dalein'],
    };
    const [t, s] = map[pinStep];
    $('pin-title').textContent = t;
    $('pin-subtitle').textContent = s;
  }

  function renderPinDots(isError) {
    document.querySelectorAll('#pin-dots .pin-dot').forEach((dot, idx) => {
      dot.classList.toggle('filled', idx < pinInput.length);
      dot.classList.toggle('error', Boolean(isError));
    });
  }

  function shakePin() {
    const dots = $('pin-dots');
    dots.classList.remove('shake');
    void dots.offsetWidth;
    dots.classList.add('shake');
  }

  function startLockout(seconds) {
    let left = seconds;
    $('pin-error').textContent = `Bahut galat attempts. ${left} sec wait karein.`;
    clearInterval(pinLockTimer);
    pinLockTimer = setInterval(() => {
      left -= 1;
      if (left <= 0) {
        clearInterval(pinLockTimer);
        $('pin-error').textContent = '';
      } else {
        $('pin-error').textContent = `Bahut galat attempts. ${left} sec wait karein.`;
      }
    }, 1000);
  }

  async function onPinComplete(pin) {
    if (pinStep === 'unlock' || pinStep === 'verifyCurrent') {
      const res = await verifyPin(pin);
      if (res.success) {
        if (pinStep === 'verifyCurrent') {
          pinStep = 'enterNew';
          pinInput = '';
          $('pin-error').textContent = '';
          renderPinHeader();
          renderPinDots(false);
        } else {
          await refreshHome();
          showScreen('screen-home');
        }
      } else if (res.lockout > 0) {
        pinInput = '';
        renderPinDots(true);
        shakePin();
        startLockout(res.lockout);
      } else {
        pinInput = '';
        renderPinDots(true);
        shakePin();
        $('pin-error').textContent = `Galat PIN. ${res.remaining} attempts bache hain.`;
      }
      return;
    }

    if (pinStep === 'enterNew') {
      pinFirstNew = pin;
      pinInput = '';
      pinStep = 'confirmNew';
      $('pin-error').textContent = '';
      renderPinHeader();
      renderPinDots(false);
      return;
    }

    if (pinStep === 'confirmNew') {
      if (pin !== pinFirstNew) {
        pinInput = '';
        pinFirstNew = '';
        pinStep = 'enterNew';
        renderPinHeader();
        renderPinDots(true);
        shakePin();
        $('pin-error').textContent = 'PIN match nahi hua. Dubara set karein.';
        return;
      }
      await saveNewPin(pin);
      if (pinMode === 'change') {
        showToast('6-digit PIN successfully update ho gaya.');
        showScreen('screen-settings');
      } else {
        showToast('6-digit PIN set! Welcome to Ducat Wallet.');
        await refreshHome();
        showScreen('screen-home');
      }
    }
  }

  // Home rendering
  async function refreshHome() {
    documents = await dbGetAll();
    const count = documents.length;
    const totalBytes = documents.reduce((s, d) => s + (d.sizeBytes || 0), 0);
    const isFull = count >= MAX_FILES;
    const left = Math.max(0, MAX_FILES - count);

    $('quota-file-count').textContent = String(count);
    $('quota-size-used').textContent = formatBytes(totalBytes);
    $('quota-pill').textContent = isFull ? 'FULL' : `${left} Left`;
    $('quota-pill').classList.toggle('full', isFull);
    $('quota-progress').style.width = `${Math.min(100, (count / MAX_FILES) * 100)}%`;
    $('quota-progress').classList.toggle('full', isFull);

    $('fab-add').classList.toggle('full', isFull);
    $('fab-label').textContent = isFull ? 'Limit Full (10/10)' : 'Add Document';

    // Quick grid
    const quickGrid = $('quick-grid');
    quickGrid.innerHTML = '';
    CATEGORIES.slice(0, 4).forEach((cat) => {
      const catCount = documents.filter((d) => d.category === cat.id).length;
      const btn = document.createElement('button');
      btn.className = 'quick-tile';
      btn.innerHTML = `
        <span class="quick-icon" style="background:${cat.soft};color:${cat.color};">${cat.icon}</span>
        <span class="quick-meta">
          <div class="quick-name">${cat.shortLabel}</div>
          <div class="quick-sub" style="color:${catCount ? cat.color : '#94A3B8'}">${catCount === 0 ? 'Tap to add' : `${catCount} saved`}</div>
        </span>
        <span class="quick-plus" style="color:${cat.color};">+</span>
      `;
      btn.onclick = () => openAddSheet(cat.id);
      quickGrid.appendChild(btn);
    });

    // Filters
    const filterRow = $('filter-row');
    filterRow.innerHTML = '';
    const allChip = document.createElement('button');
    allChip.className = `filter-chip${selectedFilter === null ? ' active' : ''}`;
    allChip.textContent = 'All';
    allChip.onclick = () => { selectedFilter = null; refreshHome(); };
    filterRow.appendChild(allChip);

    CATEGORIES.forEach((cat) => {
      const chip = document.createElement('button');
      chip.className = `filter-chip${selectedFilter === cat.id ? ' active' : ''}`;
      chip.textContent = cat.shortLabel;
      chip.onclick = () => { selectedFilter = cat.id; refreshHome(); };
      filterRow.appendChild(chip);
    });

    // Documents list
    const visible = selectedFilter ? documents.filter((d) => d.category === selectedFilter) : documents;
    $('shown-count').textContent = `${visible.length} shown`;

    const container = $('documents-container');
    container.innerHTML = '';
    if (visible.length === 0) {
      const catName = selectedFilter ? catMap[selectedFilter].label : null;
      const box = document.createElement('div');
      box.className = 'empty-box';
      box.innerHTML = `
        <div class="empty-icon">📂</div>
        <h4>${catName ? `No ${catName} Saved Yet` : 'Your Wallet is Empty'}</h4>
        <p>ID Card, Aadhaar Card, PAN Card ya Driving License ki Image / PDF save karein.<br/>(Max 10 files • Max 50 MB each)</p>
        <button class="primary-btn compact" id="empty-add-btn">${catName ? 'Add Now' : '+ Add First Document'}</button>
      `;
      container.appendChild(box);
      box.querySelector('#empty-add-btn').onclick = () => openAddSheet(selectedFilter || 'studentId');
      return;
    }

    visible.forEach((doc) => {
      const cat = catMap[doc.category] || catMap.other;
      const isPdf = doc.ext === 'pdf';
      const card = document.createElement('div');
      card.className = 'doc-card';
      card.innerHTML = `
        <div class="doc-icon" style="background:${cat.soft};color:${isPdf ? '#DC2626' : cat.color};">${isPdf ? '📕' : cat.icon}</div>
        <div class="doc-info">
          <div class="doc-title"></div>
          <div class="doc-tags">
            <span class="cat-badge" style="background:${cat.soft};color:${cat.color};">${cat.shortLabel}</span>
            <span class="doc-size">${doc.ext.toUpperCase()} • ${formatBytes(doc.sizeBytes)}</span>
          </div>
          <div class="doc-date">Saved ${formatDate(doc.createdAt)}</div>
        </div>
        <button class="doc-del-btn" title="Delete" aria-label="Delete">🗑</button>
      `;
      card.querySelector('.doc-title').textContent = doc.title;
      card.onclick = () => openViewer(doc);
      card.querySelector('.doc-del-btn').onclick = async (e) => {
        e.stopPropagation();
        await confirmAndDelete(doc);
      };
      container.appendChild(card);
    });
  }

  // Add Sheet
  function openAddSheet(initialCat = 'studentId') {
    if (documents.length >= MAX_FILES) {
      showToast(`Maximum ${MAX_FILES} files saved hain. Pehle koi purani file delete karein.`);
      return;
    }
    sheetCategory = initialCat;
    sheetTitleEdited = false;
    pickedBlob = null;
    pickedName = '';
    pickedExt = '';
    pickedValid = false;

    $('sheet-limit-pill').textContent = `${documents.length}/${MAX_FILES} • Max 50 MB`;
    $('sheet-title-input').value = catMap[sheetCategory].label;
    $('picked-preview').style.display = 'none';
    $('sheet-error').style.display = 'none';
    $('btn-save-doc').disabled = true;
    renderSheetCategories();
    $('add-sheet-backdrop').classList.add('open');
  }

  function renderSheetCategories() {
    const wrap = $('sheet-category-chips');
    wrap.innerHTML = '';
    CATEGORIES.forEach((cat) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = `cat-chip${sheetCategory === cat.id ? ' selected' : ''}`;
      btn.textContent = `${cat.icon} ${cat.label}`;
      btn.onclick = () => {
        sheetCategory = cat.id;
        if (!sheetTitleEdited) $('sheet-title-input').value = cat.label;
        renderSheetCategories();
      };
      wrap.appendChild(btn);
    });
  }

  function closeAddSheet() {
    $('add-sheet-backdrop').classList.remove('open');
  }

  function applyPickedFile(blob, name) {
    const ext = getExt(name);
    const size = blob.size;
    let error = null;

    if (!ALLOWED_EXT.includes(ext)) {
      error = 'Sirf Image (JPG, PNG, WEBP, HEIC) ya PDF file allowed hai.';
    } else if (size <= 0) {
      error = 'Selected file empty hai.';
    } else if (size > MAX_FILE_BYTES) {
      error = `File ${formatBytes(size)} ki hai. Maximum 50 MB allowed hai.`;
    }

    pickedBlob = blob;
    pickedName = name;
    pickedExt = ext;
    pickedValid = !error;

    const prev = $('picked-preview');
    prev.style.display = 'flex';
    prev.classList.toggle('invalid', Boolean(error));
    $('picked-icon').textContent = ext === 'pdf' ? '📕' : '🖼️';
    $('picked-name').textContent = name;
    $('picked-size').textContent = formatBytes(size);
    $('picked-status').textContent = error ? '!' : '✓';

    const errEl = $('sheet-error');
    if (error) {
      errEl.textContent = error;
      errEl.style.display = 'block';
    } else {
      errEl.style.display = 'none';
    }
    $('btn-save-doc').disabled = !pickedValid;
  }

  function generateSampleCardBlob(categoryId) {
    const cat = catMap[categoryId] || catMap.studentId;
    const canvas = document.createElement('canvas');
    canvas.width = 960;
    canvas.height = 600;
    const ctx = canvas.getContext('2d');

    const grad = ctx.createLinearGradient(0, 0, 960, 600);
    grad.addColorStop(0, '#1E3A8A');
    grad.addColorStop(1, '#0D9488');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, 960, 600);

    ctx.fillStyle = '#FFFFFF';
    ctx.beginPath();
    ctx.roundRect(36, 36, 888, 528, 28);
    ctx.fill();

    ctx.fillStyle = cat.color;
    ctx.fillRect(36, 36, 888, 110);

    ctx.fillStyle = '#FFFFFF';
    ctx.font = 'bold 40px sans-serif';
    ctx.fillText(`DUCAT WALLET — ${cat.label.toUpperCase()}`, 76, 105);

    ctx.fillStyle = '#E2E8F0';
    ctx.fillRect(76, 196, 190, 230);
    ctx.fillStyle = '#64748B';
    ctx.font = 'bold 26px sans-serif';
    ctx.fillText('PHOTO', 124, 320);

    ctx.fillStyle = '#0F172A';
    ctx.font = 'bold 38px sans-serif';
    ctx.fillText('Demo Student', 310, 240);
    ctx.fillStyle = '#475569';
    ctx.font = '26px sans-serif';
    ctx.fillText(`Document: ${cat.label}`, 310, 295);
    ctx.fillText('Roll / ID: DW-2026-0421', 310, 345);
    ctx.fillText('Validity: 2026 – 2028', 310, 395);

    ctx.fillStyle = '#0D9488';
    ctx.font = 'bold 22px sans-serif';
    ctx.fillText('SAMPLE TEST FILE • STORED 100% OFFLINE IN APP', 76, 515);

    return new Promise((resolve) => canvas.toBlob(resolve, 'image/png'));
  }

  function generateSamplePdfBlob(title) {
    // Minimal valid 1-page PDF document with text
    const safeTitle = title.replace(/[()\\]/g, '');
    const stream = `BT /F1 20 Tf 60 720 Td (Ducat Wallet - Sample PDF) Tj 0 -36 Td /F1 14 Tf (${safeTitle}) Tj 0 -28 Td (Stored 100% locally inside the app.) Tj 0 -24 Td (Max 10 files | Max 50 MB per file.) Tj ET`;
    const parts = [
      '%PDF-1.4\n',
      '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n',
      '2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n',
      '3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj\n',
      `4 0 obj << /Length ${stream.length} >> stream\n${stream}\nendstream endobj\n`,
      '5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n',
    ];
    let body = '';
    const offsets = [0];
    for (let i = 0; i < parts.length; i++) {
      if (i > 0) offsets.push(body.length);
      body += parts[i];
    }
    const xrefPos = body.length;
    let xref = `xref\n0 ${offsets.length}\n0000000000 65535 f \n`;
    for (let i = 1; i < offsets.length; i++) {
      xref += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
    }
    const trailer = `trailer << /Size ${offsets.length} /Root 1 0 R >>\nstartxref\n${xrefPos}\n%%EOF`;
    return new Blob([body + xref + trailer], { type: 'application/pdf' });
  }

  // Viewer
  function openViewer(doc) {
    activeDoc = doc;
    zoomLevel = 1;
    if (activeObjectUrl) URL.revokeObjectURL(activeObjectUrl);
    activeObjectUrl = URL.createObjectURL(doc.blob);

    const cat = catMap[doc.category] || catMap.other;
    $('viewer-title').textContent = doc.title;
    $('viewer-cat-pill').textContent = cat.label;
    $('viewer-meta').textContent = `${doc.ext.toUpperCase()} • ${formatBytes(doc.sizeBytes)}`;
    $('viewer-date').textContent = formatDate(doc.createdAt);

    const body = $('viewer-body');
    body.innerHTML = '';
    if (doc.ext === 'pdf') {
      const iframe = document.createElement('iframe');
      iframe.src = activeObjectUrl;
      iframe.title = doc.title;
      body.appendChild(iframe);
      $('viewer-zoom-bar').style.display = 'none';
    } else {
      const img = document.createElement('img');
      img.src = activeObjectUrl;
      img.alt = doc.title;
      img.id = 'viewer-img';
      body.appendChild(img);
      $('viewer-zoom-bar').style.display = 'flex';
      $('zoom-level').textContent = '100%';
    }
    showScreen('screen-viewer');
  }

  function applyZoom() {
    const img = $('viewer-img');
    if (img) img.style.transform = `scale(${zoomLevel})`;
    $('zoom-level').textContent = `${Math.round(zoomLevel * 100)}%`;
  }

  async function confirmAndDelete(doc) {
    const ok = await showDialog({
      title: 'Delete Document?',
      message: `"${doc.title}" app storage se permanently delete ho jayega.`,
      confirmText: 'Delete',
      danger: true,
    });
    if (!ok) return false;
    await dbDelete(doc.id);
    await refreshHome();
    showToast('Document delete ho gaya.');
    return true;
  }

  // Settings
  function openSettings() {
    const totalBytes = documents.reduce((s, d) => s + (d.sizeBytes || 0), 0);
    $('set-file-count').textContent = `${documents.length} / ${MAX_FILES}`;
    $('set-space-used').textContent = formatBytes(totalBytes);
    $('set-autolock').checked = localStorage.getItem(LS_AUTOLOCK) !== 'false';
    showScreen('screen-settings');
  }

  async function resetFullWallet() {
    await dbClear();
    localStorage.removeItem(LS_PIN_HASH);
    localStorage.removeItem(LS_PIN_SALT);
    localStorage.removeItem(LS_FAILED);
    localStorage.removeItem(LS_LOCKOUT);
    documents = [];
    selectedFilter = null;
    openPinScreen('setup');
  }

  // Wire events
  function bindEvents() {
    document.querySelectorAll('.key-btn[data-digit]').forEach((btn) => {
      btn.onclick = () => {
        if (getLockoutLeft() > 0) return;
        if (pinInput.length >= PIN_LENGTH) return;
        pinInput += btn.dataset.digit;
        $('pin-error').textContent = '';
        renderPinDots(false);
        if (pinInput.length === PIN_LENGTH) {
          setTimeout(() => onPinComplete(pinInput), 110);
        }
      };
    });

    $('pin-backspace').onclick = () => {
      if (!pinInput) return;
      pinInput = pinInput.slice(0, -1);
      $('pin-error').textContent = '';
      renderPinDots(false);
    };

    $('pin-back-btn').onclick = () => showScreen('screen-settings');

    $('pin-forgot-btn').onclick = async () => {
      const ok = await showDialog({
        title: 'Reset Ducat Wallet?',
        message: 'Ye app 100% offline hai. Reset karne par sabhi saved documents aur purana PIN delete ho jayenge aur aap naya 6-digit PIN bana payenge.',
        confirmText: 'Reset & Delete',
        danger: true,
      });
      if (ok) await resetFullWallet();
    };

    $('btn-lock-now').onclick = () => openPinScreen('unlock');
    $('btn-open-settings').onclick = openSettings;
    $('fab-add').onclick = () => openAddSheet(selectedFilter || 'studentId');

    $('add-sheet-backdrop').onclick = (e) => {
      if (e.target === $('add-sheet-backdrop')) closeAddSheet();
    };

    $('sheet-title-input').oninput = () => { sheetTitleEdited = true; };

    ['input-camera', 'input-gallery', 'input-pdf'].forEach((id) => {
      const el = $(id);
      el.addEventListener('click', () => { externalPickerActive = true; });
      el.addEventListener('change', () => {
        externalPickerActive = false;
        const file = el.files && el.files[0];
        if (file) applyPickedFile(file, file.name);
        el.value = '';
      });
    });

    $('btn-use-sample').onclick = async () => {
      const blob = await generateSampleCardBlob(sheetCategory);
      applyPickedFile(blob, `${sheetCategory}_sample.png`);
    };

    $('btn-use-sample-pdf').onclick = () => {
      const title = $('sheet-title-input').value.trim() || catMap[sheetCategory].label;
      const blob = generateSamplePdfBlob(title);
      applyPickedFile(blob, `${sheetCategory}_sample.pdf`);
    };

    $('btn-save-doc').onclick = async () => {
      if (!pickedValid || !pickedBlob) return;
      if (documents.length >= MAX_FILES) {
        $('sheet-error').textContent = `Maximum ${MAX_FILES} files limit poori ho gayi hai.`;
        $('sheet-error').style.display = 'block';
        return;
      }
      const title = $('sheet-title-input').value.trim() || catMap[sheetCategory].label;
      const record = {
        id: `doc_${Date.now()}_${Math.random().toString(16).slice(2, 8)}`,
        title,
        category: sheetCategory,
        originalFileName: pickedName,
        ext: pickedExt,
        sizeBytes: pickedBlob.size,
        blob: pickedBlob,
        createdAt: new Date().toISOString(),
      };
      await dbPut(record);
      closeAddSheet();
      await refreshHome();
      showToast(`"${title}" wallet mein save ho gaya.`);
    };

    // Viewer actions
    $('viewer-back-btn').onclick = () => {
      if (activeObjectUrl) URL.revokeObjectURL(activeObjectUrl);
      activeObjectUrl = null;
      activeDoc = null;
      showScreen('screen-home');
    };
    $('zoom-in').onclick = () => { zoomLevel = Math.min(4, zoomLevel + 0.5); applyZoom(); };
    $('zoom-out').onclick = () => { zoomLevel = Math.max(0.5, zoomLevel - 0.5); applyZoom(); };
    $('zoom-reset').onclick = () => { zoomLevel = 1; applyZoom(); };

    $('viewer-rename-btn').onclick = async () => {
      if (!activeDoc) return;
      const newName = await showDialog({
        title: 'Rename Document',
        message: 'Naya document title enter karein:',
        confirmText: 'Save',
        inputValue: activeDoc.title,
      });
      if (!newName || newName === activeDoc.title) return;
      activeDoc.title = newName;
      await dbPut(activeDoc);
      $('viewer-title').textContent = newName;
      await refreshHome();
      showToast('Document rename ho gaya.');
    };

    $('viewer-share-btn').onclick = () => {
      if (!activeDoc || !activeObjectUrl) return;
      const a = document.createElement('a');
      a.href = activeObjectUrl;
      a.download = `${activeDoc.title}.${activeDoc.ext}`;
      a.click();
      showToast('Document download started.');
    };

    $('viewer-delete-btn').onclick = async () => {
      if (!activeDoc) return;
      const deleted = await confirmAndDelete(activeDoc);
      if (deleted) {
        if (activeObjectUrl) URL.revokeObjectURL(activeObjectUrl);
        activeObjectUrl = null;
        activeDoc = null;
        showScreen('screen-home');
      }
    };

    // Settings
    $('settings-back-btn').onclick = () => showScreen('screen-home');
    $('set-change-pin').onclick = () => openPinScreen('change');
    $('set-autolock').onchange = (e) => {
      localStorage.setItem(LS_AUTOLOCK, e.target.checked ? 'true' : 'false');
    };
    $('set-clear-docs').onclick = async () => {
      if (documents.length === 0) {
        showToast('Koi document saved nahi hai.');
        return;
      }
      const ok = await showDialog({
        title: 'Clear All Documents?',
        message: `Sabhi ${documents.length} saved documents delete ho jayenge. Aapka PIN safe rahega.`,
        confirmText: 'Delete All',
        danger: true,
      });
      if (!ok) return;
      await dbClear();
      await refreshHome();
      showToast('Sabhi documents delete ho gaye.');
      showScreen('screen-home');
    };
    $('set-reset-wallet').onclick = async () => {
      const ok = await showDialog({
        title: 'Reset Full Wallet?',
        message: 'Isse aapka 6-digit PIN aur saare saved documents permanently delete ho jayenge.',
        confirmText: 'Reset Wallet',
        danger: true,
      });
      if (ok) await resetFullWallet();
    };

    // Auto-lock on tab switch/background
    document.addEventListener('visibilitychange', () => {
      if (document.hidden && !externalPickerActive) {
        const autoLock = localStorage.getItem(LS_AUTOLOCK) !== 'false';
        const isHomeOpen = $('screen-home').classList.contains('active')
          || $('screen-viewer').classList.contains('active')
          || $('screen-settings').classList.contains('active');
        if (autoLock && isHomeOpen && hasPin()) {
          openPinScreen('unlock');
        }
      }
    });
  }

  async function init() {
    bindEvents();
    await openDb();
    setTimeout(() => {
      openPinScreen(hasPin() ? 'unlock' : 'setup');
    }, 350);
  }

  init();
})();
