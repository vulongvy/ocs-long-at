// OCS LONG AT - Chrome Multi-Profile & Grouped Fast Shortcuts Engine
const STORAGE_KEY = 'ocs_long_at_profiles_v4';

let profiles = [];
let currentProfile = null;
let currentPlatformGroup = 'muse'; // 'muse' | 'fb' | 'yt' | 'all'
let currentFbFilter = 'all'; // 'all' | 'logged_in' | 'logged_out'
let currentSearchQuery = '';

// Initialize 24 Profiles with Chrome Multi-Tab & FB Login status
function initLocalData() {
  const saved = localStorage.getItem(STORAGE_KEY);
  if (saved) {
    try {
      profiles = JSON.parse(saved);
    } catch (e) {
      profiles = [];
    }
  }

  if (!profiles || profiles.length === 0) {
    profiles = [];
    for (let i = 1; i <= 24; i++) {
      // Profiles 1 to 16 have FB Logged in (Chấm xanh), 17 to 24 not logged in (Chấm đỏ)
      const isFbLoggedIn = i <= 16;
      profiles.push({
        id: 'ocs-p-' + i,
        index: i,
        name: 'Muse ' + i,
        fbLoggedIn: isFbLoggedIn, // 🟢 true: Đã ĐN FB | 🔴 false: Chưa ĐN FB
        proxy: i % 2 === 0 ? `103.142.10.${100 + i}:8080` : '',
        tabs: [
          {
            id: 'tab-init-' + i,
            title: `Muse.ai Studio (Muse ${i})`,
            url: 'https://muse.ai',
            service: 'muse',
            iconClass: 'fa-solid fa-wave-square sc-muse'
          }
        ],
        activeTabId: 'tab-init-' + i,
        createdAt: new Date().toISOString(),
        history: [
          {
            id: 'h-' + Date.now() + '-' + i,
            title: `Khởi tạo Profile Muse ${i}`,
            url: 'https://muse.ai',
            time: 'Hôm nay'
          }
        ]
      });
    }
    saveLocalData();
  }
}

function saveLocalData() {
  localStorage.setItem(STORAGE_KEY, JSON.stringify(profiles));
  updateDashboardKPIs();
  renderGroupShortcutsGrid();
}

// Update Top Dashboard KPIs
function updateDashboardKPIs() {
  const total = profiles.length;
  const loggedInCount = profiles.filter(p => p.fbLoggedIn).length;
  const loggedOutCount = total - loggedInCount;

  document.getElementById('kpiTotal').innerText = total;
  document.getElementById('kpiFbLoggedIn').innerText = loggedInCount;
  document.getElementById('kpiFbLoggedOut').innerText = loggedOutCount;

  const chipLoggedIn = document.getElementById('chipTabLoggedIn');
  if (chipLoggedIn) chipLoggedIn.innerHTML = `<span class="status-indicator-dot" style="background:#16a34a; box-shadow:0 0 5px #22c55e;"></span> Đã ĐN FB (${loggedInCount})`;
  
  const chipLoggedOut = document.getElementById('chipTabLoggedOut');
  if (chipLoggedOut) chipLoggedOut.innerHTML = `<span class="status-indicator-dot" style="background:#dc2626; box-shadow:0 0 5px #ef4444;"></span> Chưa ĐN FB (${loggedOutCount})`;

  const elSettingsCount = document.getElementById('settingsProfileCount');
  if (elSettingsCount) elSettingsCount.innerText = `${total} Profiles`;
}

// Switch Group Category: Muse AI, Facebook, YouTube, All
function setPlatformGroup(group, btn) {
  currentPlatformGroup = group;
  document.querySelectorAll('.platform-group-pill').forEach(p => p.classList.remove('active'));
  if (btn) btn.classList.add('active');
  renderGroupShortcutsGrid();
}

// Filter FB status: all, logged_in (xanh), logged_out (đỏ)
function setFilterTab(status, btn) {
  currentFbFilter = status;
  document.querySelectorAll('.category-chip').forEach(c => c.classList.remove('active'));
  if (btn) btn.classList.add('active');
  renderGroupShortcutsGrid();
}

function handleSearch() {
  const val = document.getElementById('globalSearchInput').value.trim();
  currentSearchQuery = val;
  document.getElementById('btnClearSearch').style.display = val ? 'block' : 'none';
  renderGroupShortcutsGrid();
}

function clearSearch() {
  document.getElementById('globalSearchInput').value = '';
  currentSearchQuery = '';
  document.getElementById('btnClearSearch').style.display = 'none';
  renderGroupShortcutsGrid();
}

// ========================================================
// RENDER LƯỚI PHÍM TẮT PHÂN NHÓM (MUSE, FB, YOUTUBE)
// ========================================================

function renderGroupShortcutsGrid() {
  const container = document.getElementById('compactGridContainer');
  if (!container) return;
  container.innerHTML = '';

  let list = [...profiles];

  // Filter FB status if active
  if (currentFbFilter === 'logged_in') {
    list = list.filter(p => p.fbLoggedIn);
  } else if (currentFbFilter === 'logged_out') {
    list = list.filter(p => !p.fbLoggedIn);
  }

  // Filter search
  if (currentSearchQuery) {
    const q = currentSearchQuery.toLowerCase();
    list = list.filter(p => p.name.toLowerCase().includes(q) || (p.proxy && p.proxy.includes(q)));
  }

  if (list.length === 0) {
    container.innerHTML = `<div style="grid-column: 1 / -1; text-align:center; padding:30px; color:#94a3b8; font-size:13px;">Không có profile nào phù hợp.</div>`;
    return;
  }

  list.forEach(p => {
    let displayName = p.name;
    let targetUrl = 'https://muse.ai';
    let serviceBadge = 'Muse';

    if (currentPlatformGroup === 'fb') {
      displayName = `FB ${p.index}`;
      targetUrl = 'https://m.facebook.com';
      serviceBadge = 'Facebook';
    } else if (currentPlatformGroup === 'yt') {
      displayName = `YT ${p.index}`;
      targetUrl = 'https://m.youtube.com';
      serviceBadge = 'YouTube';
    } else {
      displayName = `Muse ${p.index}`;
      targetUrl = 'https://muse.ai';
    }

    // STATUS RÕ RÀNG: CHẤM XANH = ĐÃ ĐĂNG NHẬP FB | CHẤM ĐỎ = CHƯA ĐĂNG NHẬP
    const isGreen = p.fbLoggedIn;
    const statusDotClass = isGreen ? 'green' : 'red';
    const statusText = isGreen ? 'Đã ĐN' : 'Chưa ĐN';

    const card = document.createElement('div');
    card.className = 'grid-profile-card';
    // Click vào là mở trình duyệt Chrome thẳng vào tài khoản đó!
    card.onclick = () => launchProfileChrome(p.id, targetUrl, serviceBadge);

    card.innerHTML = `
      <img src="logo.png" class="grid-avatar-img">
      <span class="grid-profile-title">${displayName}</span>
      <div class="grid-status-sub ${statusDotClass}" title="Bấm để đổi trạng thái FB">
        <span class="status-indicator-dot"></span>
        <span>${statusText}</span>
      </div>
    `;

    container.appendChild(card);
  });
}

// ========================================================
// MỞ PROFILE CHROME ĐA TAB
// ========================================================

function launchProfileChrome(profileId, targetUrl, serviceName) {
  currentProfile = profiles.find(p => p.id === profileId);
  if (!currentProfile) return;

  // Check if profile already has this tab open, or add/switch to it
  if (!currentProfile.tabs || currentProfile.tabs.length === 0) {
    currentProfile.tabs = [
      {
        id: 'tab-' + Date.now(),
        title: serviceName || 'Trang chủ',
        url: targetUrl || 'https://muse.ai',
        iconClass: getIconForUrl(targetUrl)
      }
    ];
    currentProfile.activeTabId = currentProfile.tabs[0].id;
  } else if (targetUrl) {
    // If opening with a specific target (e.g. from FB shortcut)
    const existingTab = currentProfile.tabs.find(t => t.url === targetUrl);
    if (existingTab) {
      currentProfile.activeTabId = existingTab.id;
    } else {
      // Add as a new tab in this profile!
      const newTab = {
        id: 'tab-' + Date.now(),
        title: serviceName || targetUrl.replace('https://', '').split('/')[0],
        url: targetUrl,
        iconClass: getIconForUrl(targetUrl)
      };
      currentProfile.tabs.push(newTab);
      currentProfile.activeTabId = newTab.id;
    }
  }

  saveLocalData();
  renderChromeWindow();
  document.getElementById('smartBrowserOverlay').classList.add('active');
}

function closeBrowser() {
  document.getElementById('smartBrowserOverlay').classList.remove('active');
  document.getElementById('profileDropdown').style.display = 'none';
}

function getIconForUrl(url) {
  if (!url) return 'fa-solid fa-globe chrome-tab-favicon newtab';
  if (url.includes('muse.ai')) return 'fa-solid fa-wave-square chrome-tab-favicon muse';
  if (url.includes('facebook.com')) return 'fa-brands fa-facebook chrome-tab-favicon fb';
  if (url.includes('youtube.com')) return 'fa-brands fa-youtube chrome-tab-favicon yt';
  return 'fa-solid fa-globe chrome-tab-favicon';
}

// ========================================================
// RENDER GIAO DIỆN CHUẨN GOOGLE CHROME
// ========================================================

function renderChromeWindow() {
  if (!currentProfile) return;

  // 1. Render Chrome Tabs Strip + Nút (+)
  const tabStrip = document.getElementById('chromeTabStrip');
  tabStrip.innerHTML = '';

  currentProfile.tabs.forEach(tab => {
    const isActive = tab.id === currentProfile.activeTabId;
    const tabEl = document.createElement('div');
    tabEl.className = 'chrome-tab' + (isActive ? ' active' : '');
    tabEl.onclick = () => switchChromeTab(tab.id);

    tabEl.innerHTML = `
      <i class="${tab.iconClass || getIconForUrl(tab.url)}"></i>
      <span class="chrome-tab-title">${tab.title || 'Tab Mới'}</span>
      <span class="chrome-tab-close" onclick="closeChromeTab('${tab.id}', event)" title="Đóng tab">
        <i class="fa-solid fa-xmark"></i>
      </span>
    `;
    tabStrip.appendChild(tabEl);
  });

  // Nút (+) Thêm tab mới kiểu Chrome
  const btnAddTab = document.createElement('button');
  btnAddTab.className = 'chrome-btn-new-tab';
  btnAddTab.title = 'Mở tab mới (+)';
  btnAddTab.innerHTML = '<i class="fa-solid fa-plus"></i>';
  btnAddTab.onclick = () => addNewChromeTab();
  tabStrip.appendChild(btnAddTab);

  // 2. Update Omnibox & Profile Avatar
  const activeTab = getActiveTab();
  const omniboxInput = document.getElementById('chromeOmniboxInput');
  omniboxInput.value = (activeTab && activeTab.url) ? activeTab.url : '';
  
  document.getElementById('chromeProfileAvatar').innerText = `M${currentProfile.index}`;
  document.getElementById('chromeProfileAvatar').title = `Profile: ${currentProfile.name}`;

  // Update Toggle FB Button
  const btnToggleFb = document.getElementById('btnToggleFbCurrent');
  if (btnToggleFb) {
    const isGreen = currentProfile.fbLoggedIn;
    btnToggleFb.innerHTML = `
      <span class="status-indicator-dot" style="background:${isGreen ? '#16a34a' : '#dc2626'}; box-shadow:0 0 5px ${isGreen ? '#22c55e' : '#ef4444'};"></span>
      <span>FB: ${isGreen ? 'Đã ĐN' : 'Chưa ĐN'}</span>
    `;
  }

  // 3. Render Web Page Viewport
  renderActiveTabContent(activeTab);
}

function getActiveTab() {
  if (!currentProfile || !currentProfile.tabs) return null;
  return currentProfile.tabs.find(t => t.id === currentProfile.activeTabId) || currentProfile.tabs[0];
}

// Switch Tab
function switchChromeTab(tabId) {
  if (!currentProfile) return;
  currentProfile.activeTabId = tabId;
  saveLocalData();
  renderChromeWindow();
}

// Close Tab
function closeChromeTab(tabId, event) {
  if (event) event.stopPropagation();
  if (!currentProfile) return;

  const idx = currentProfile.tabs.findIndex(t => t.id === tabId);
  if (idx !== -1) {
    currentProfile.tabs.splice(idx, 1);
    // If no tabs left, create a fresh New Tab
    if (currentProfile.tabs.length === 0) {
      addNewChromeTab();
      return;
    }
    // Set active tab to nearest
    const newIdx = Math.max(0, idx - 1);
    currentProfile.activeTabId = currentProfile.tabs[newIdx].id;
    saveLocalData();
    renderChromeWindow();
  }
}

// Add New Tab (+)
function addNewChromeTab(initialUrl = '') {
  if (!currentProfile) return;

  const newTab = {
    id: 'tab-' + Date.now(),
    title: initialUrl ? initialUrl.replace('https://', '').split('/')[0] : 'Tab mới',
    url: initialUrl,
    iconClass: getIconForUrl(initialUrl)
  };

  currentProfile.tabs.push(newTab);
  currentProfile.activeTabId = newTab.id;
  saveLocalData();
  renderChromeWindow();
}

// Navigate Current Tab (From Omnibox or Bookmarks Bar)
function navigateActiveTab(url) {
  const tab = getActiveTab();
  if (!tab) {
    addNewChromeTab(url);
    return;
  }

  tab.url = url;
  if (url.includes('muse.ai')) {
    tab.title = 'Muse.ai Studio';
  } else if (url.includes('facebook.com')) {
    tab.title = 'Facebook';
    // When visiting Facebook, automatically mark FB as logged in
    currentProfile.fbLoggedIn = true;
  } else if (url.includes('youtube.com')) {
    tab.title = 'YouTube';
  } else {
    tab.title = url.replace('https://', '').split('/')[0];
  }
  tab.iconClass = getIconForUrl(url);

  saveLocalData();
  renderChromeWindow();
}

// Render Active Tab Content (Or Chrome New Tab Page if blank)
function renderActiveTabContent(tab) {
  const canvas = document.getElementById('chromeWebpageCanvas');
  if (!canvas) return;

  if (!tab || !tab.url || tab.url.trim() === '') {
    // CHROME NEW TAB PAGE (Trang tab mới chuẩn Chrome)
    canvas.innerHTML = `
      <div class="chrome-new-tab-page">
        <div class="chrome-google-logo">
          <span class="chrome-g-blue">G</span><span class="chrome-g-red">o</span><span class="chrome-g-yellow">o</span><span class="chrome-g-blue">g</span><span class="chrome-g-green">l</span><span class="chrome-g-red">e</span>
        </div>

        <div class="chrome-search-box-large">
          <i class="fa-solid fa-magnifying-glass"></i>
          <input type="text" placeholder="Tìm kiếm trên Google hoặc nhập URL" onkeydown="if(event.key==='Enter') navigateActiveTab('https://www.google.com/search?q='+encodeURIComponent(this.value))">
        </div>

        <!-- Shortcuts Speed Dial -->
        <div class="chrome-shortcuts-grid">
          <div class="chrome-shortcut-card" onclick="navigateActiveTab('https://muse.ai')">
            <div class="chrome-shortcut-icon sc-muse"><i class="fa-solid fa-wave-square"></i></div>
            <span>Muse.ai</span>
          </div>
          <div class="chrome-shortcut-card" onclick="navigateActiveTab('https://m.facebook.com')">
            <div class="chrome-shortcut-icon sc-fb"><i class="fa-brands fa-facebook-f"></i></div>
            <span>Facebook</span>
          </div>
          <div class="chrome-shortcut-card" onclick="navigateActiveTab('https://m.youtube.com')">
            <div class="chrome-shortcut-icon sc-yt"><i class="fa-brands fa-youtube"></i></div>
            <span>YouTube</span>
          </div>
          <div class="chrome-shortcut-card" onclick="addNewChromeTab()">
            <div class="chrome-shortcut-icon sc-add"><i class="fa-solid fa-plus"></i></div>
            <span>Thêm lối tắt</span>
          </div>
        </div>
      </div>
    `;
  } else {
    // ACTIVE WEB PAGE
    renderWebPageSimulation(tab.url);
  }
}

// Render Web Page Content
function renderWebPageSimulation(url) {
  const canvas = document.getElementById('chromeWebpageCanvas');
  const pName = currentProfile.name;

  if (url.includes('muse.ai')) {
    canvas.innerHTML = `
      <div class="muse-live-app">
        <div class="muse-app-nav">
          <div class="muse-brand"><i class="fa-solid fa-wave-square" style="color:#8b5cf6; font-size:20px;"></i><strong>muse.ai</strong></div>
          <div class="muse-user-badge"><span class="user-status-dot"></span><span>${pName}</span><i class="fa-solid fa-circle-user" style="color:#0284c7; font-size:18px;"></i></div>
        </div>
        <div class="muse-workspace">
          <div class="muse-welcome-card">
            <div class="muse-hero-text">
              <h3>Không gian làm việc Muse.ai</h3>
              <p>Tài khoản: <code>muse_${currentProfile.index}@gmail.com</code> (100% Isolated)</p>
            </div>
          </div>
          <div class="muse-section-header">
            <h4>Dự án Video của ${pName}</h4>
            <button class="muse-upload-btn"><i class="fa-solid fa-cloud-arrow-up"></i> Upload</button>
          </div>
          <div class="muse-project-grid">
            <div class="muse-project-item">
              <div class="project-thumb thumb-1"><i class="fa-solid fa-play"></i></div>
              <div class="project-info"><h5>AI_Video_Render_${currentProfile.index}.mp4</h5><span>1080p • Đã đăng nhập</span></div>
            </div>
          </div>
        </div>
      </div>
    `;
  } else if (url.includes('facebook.com')) {
    canvas.innerHTML = `
      <div style="background:#f0f2f5; min-height:100%; padding:14px; font-family:sans-serif;">
        <div style="background:#ffffff; border-radius:12px; padding:12px; display:flex; align-items:center; gap:10px; margin-bottom:12px; box-shadow:0 1px 4px rgba(0,0,0,0.06);">
          <i class="fa-brands fa-facebook" style="color:#1877f2; font-size:32px;"></i>
          <div>
            <div style="font-weight:700; font-size:14px; color:#050505;">Tài khoản Facebook: ${pName}</div>
            <div style="font-size:11px; color:#16a34a; font-weight:600;"><span class="status-indicator-dot" style="background:#16a34a; display:inline-block; margin-right:4px;"></span> Đã đăng nhập (Phiên riêng biệt)</div>
          </div>
        </div>
        <div style="background:#ffffff; border-radius:12px; padding:14px; box-shadow:0 1px 4px rgba(0,0,0,0.06);">
          <div style="font-size:12.5px; color:#65676b; line-height:1.5;">Bảng tin Facebook hoạt động độc lập trong Profile này. Bạn có thể mở thêm Tab Facebook khác hoặc Tab Muse.ai cùng lúc bằng nút <strong>[+]</strong> ở trên.</div>
        </div>
      </div>
    `;
  } else if (url.includes('youtube.com')) {
    canvas.innerHTML = `
      <div style="background:#0f0f0f; min-height:100%; color:#ffffff; padding:14px;">
        <div style="display:flex; align-items:center; gap:8px; margin-bottom:16px;">
          <i class="fa-brands fa-youtube" style="color:#ff0000; font-size:28px;"></i>
          <span style="font-weight:700; font-size:16px;">YouTube (${pName})</span>
        </div>
        <div style="background:#272727; border-radius:12px; padding:14px;">
          <div style="font-size:13px; font-weight:600;">Kênh YouTube của Profile ${pName}</div>
          <p style="font-size:11px; color:#aaaaaa; margin-top:4px;">Cookie và lịch sử xem của tài khoản YouTube này tách biệt hoàn toàn.</p>
        </div>
      </div>
    `;
  } else {
    canvas.innerHTML = `
      <div style="padding:30px; text-align:center;">
        <i class="fa-solid fa-globe" style="font-size:48px; color:#0284c7; margin-bottom:12px;"></i>
        <h3>${url}</h3>
        <p style="color:#64748b; font-size:12px; margin-top:6px;">Duyệt web độc lập trên Profile: ${pName}</p>
      </div>
    `;
  }
}

// Omnibox Navigation Handler
function handleBrowserKey(e) {
  if (e.key === 'Enter') {
    let val = document.getElementById('chromeOmniboxInput').value.trim();
    if (!val) return;
    if (!val.startsWith('http://') && !val.startsWith('https://')) {
      if (val.includes('.') && !val.includes(' ')) {
        val = 'https://' + val;
      } else {
        val = 'https://www.google.com/search?q=' + encodeURIComponent(val);
      }
    }
    navigateActiveTab(val);
  }
}

function historyBack() {
  alert('Đã quay lại trang trước!');
}

function historyForward() {
  alert('Đã chuyển tiếp trang sau!');
}

function reloadBrowserPage() {
  const activeTab = getActiveTab();
  if (activeTab && activeTab.url) {
    navigateActiveTab(activeTab.url);
  }
}

// Toggle FB Login status of current profile
function toggleFbLoginCurrentProfile() {
  if (!currentProfile) return;
  currentProfile.fbLoggedIn = !currentProfile.fbLoggedIn;
  saveLocalData();
  renderChromeWindow();
  alert(`Đã đổi trạng thái Profile [${currentProfile.name}] thành: ${currentProfile.fbLoggedIn ? '🟢 Đã ĐN FB' : '🔴 Chưa ĐN FB'}`);
}

// Profile Switcher Dropdown
function toggleProfileDropdown() {
  const dropdown = document.getElementById('profileDropdown');
  if (dropdown.style.display === 'none' || dropdown.style.display === '') {
    const listContainer = document.getElementById('dropdownListContainer');
    listContainer.innerHTML = '';
    profiles.forEach(p => {
      const isGreen = p.fbLoggedIn;
      const row = document.createElement('div');
      row.className = 'dropdown-item-row' + (currentProfile && p.id === currentProfile.id ? ' active' : '');
      row.innerHTML = `
        <span><img src="logo.png" style="width:16px; height:16px; border-radius:50%; vertical-align:middle; margin-right:6px;"> ${p.name}</span>
        <span class="status-indicator-dot" style="background:${isGreen ? '#16a34a' : '#dc2626'}; box-shadow:0 0 5px ${isGreen ? '#22c55e' : '#ef4444'};"></span>
      `;
      row.onclick = () => {
        dropdown.style.display = 'none';
        launchProfileChrome(p.id);
      };
      listContainer.appendChild(row);
    });
    dropdown.style.display = 'flex';
  } else {
    dropdown.style.display = 'none';
  }
}

function filterDropdownList() {
  const query = document.getElementById('dropdownSearchInput').value.toLowerCase();
  document.querySelectorAll('.dropdown-item-row').forEach(row => {
    const text = row.innerText.toLowerCase();
    row.style.display = text.includes(query) ? 'flex' : 'none';
  });
}

// Modals: Add & Batch
function openAddModal() {
  document.getElementById('inpProfileName').value = `Muse ${profiles.length + 1}`;
  document.getElementById('addProfileModal').style.display = 'flex';
}

function closeAddModal() {
  document.getElementById('addProfileModal').style.display = 'none';
}

function submitCreateProfile() {
  const name = document.getElementById('inpProfileName').value.trim() || `Muse ${profiles.length + 1}`;
  const isFbLoggedIn = document.getElementById('inpProfileFbStatus').value === 'logged_in';
  const proxy = document.getElementById('inpProfileProxy').value.trim();

  profiles.push({
    id: 'ocs-p-' + Date.now(),
    index: profiles.length + 1,
    name: name,
    fbLoggedIn: isFbLoggedIn,
    proxy: proxy,
    tabs: [
      {
        id: 'tab-' + Date.now(),
        title: 'Muse.ai',
        url: 'https://muse.ai',
        iconClass: 'fa-solid fa-wave-square sc-muse'
      }
    ],
    activeTabId: 'tab-' + Date.now(),
    createdAt: new Date().toISOString(),
    history: []
  });

  saveLocalData();
  closeAddModal();
}

function openBatchModal() {
  document.getElementById('batchCreateModal').style.display = 'flex';
}

function closeBatchModal() {
  document.getElementById('batchCreateModal').style.display = 'none';
}

function submitBatchCreate() {
  const prefix = document.getElementById('batchPrefix').value.trim() || 'Muse';
  const count = parseInt(document.getElementById('batchCount').value) || 10;
  const startIndex = profiles.length + 1;

  for (let i = 0; i < count; i++) {
    const idx = startIndex + i;
    profiles.push({
      id: 'ocs-p-' + idx + '-' + Date.now(),
      index: idx,
      name: `${prefix} ${idx}`,
      fbLoggedIn: false, // Default red dot (Chưa ĐN)
      proxy: '',
      tabs: [
        {
          id: 'tab-' + Date.now() + '-' + i,
          title: 'Muse.ai',
          url: 'https://muse.ai',
          iconClass: 'fa-solid fa-wave-square sc-muse'
        }
      ],
      activeTabId: 'tab-' + Date.now() + '-' + i,
      createdAt: new Date().toISOString(),
      history: []
    });
  }

  saveLocalData();
  closeBatchModal();
}

function openSettingsModal() {
  document.getElementById('settingsModal').style.display = 'flex';
}

function closeSettingsModal() {
  document.getElementById('settingsModal').style.display = 'none';
}

function resetAllProfilesToDefault() {
  const ok = confirm('Bạn có chắc muốn đặt lại 24 Profiles mặc định không?');
  if (ok) {
    localStorage.removeItem(STORAGE_KEY);
    profiles = [];
    initLocalData();
    closeSettingsModal();
    alert('Đã khôi phục 24 Profiles mặc định!');
  }
}

// Backup & Restore
function openBackupAndRestoreModal() {
  const modal = document.createElement('div');
  modal.className = 'smart-modal-sheet';
  modal.id = 'dynamicBackupModal';

  modal.innerHTML = `
    <div class="modal-content-card">
      <div class="modal-card-header">
        <h3><i class="fa-solid fa-database"></i> Trung Tâm Sao Lưu & Phục Hồi</h3>
        <button onclick="closeDynamicModal()"><i class="fa-solid fa-xmark"></i></button>
      </div>
      <p style="font-size:12px; color:#64748b;">Hệ thống lưu trữ 100% Local Data. Bạn có thể sao lưu để chuyển máy hoặc dự phòng.</p>
      
      <div class="backup-hub-box">
        <div class="backup-card-action">
          <h4><i class="fa-solid fa-cloud-arrow-down" style="color:#0284c7;"></i> 1. Sao Lưu Toàn Bộ (Backup)</h4>
          <p>Xuất toàn bộ ${profiles.length} profiles, trạng thái FB xanh/đỏ, các tabs và cookie ra file <strong>.json</strong>.</p>
          <button class="modal-submit-btn" onclick="triggerDownloadBackupFile()">
            <i class="fa-solid fa-download"></i> Tải File Sao Lưu (.json)
          </button>
        </div>

        <div class="backup-card-action">
          <h4><i class="fa-solid fa-cloud-arrow-up" style="color:#16a34a;"></i> 2. Phục Hồi Dữ Liệu (Restore)</h4>
          <p>Nạp lại file sao lưu để phục hồi toàn bộ profiles.</p>
          <input type="file" id="inpRestoreBackupFile" accept=".json" style="display:none;" onchange="handleRestoreFileSelected(event)">
          <button class="modal-submit-btn success-bg" onclick="document.getElementById('inpRestoreBackupFile').click()">
            <i class="fa-solid fa-upload"></i> Chọn File Để Phục Hồi
          </button>
        </div>
      </div>
    </div>
  `;

  document.body.appendChild(modal);
}

function closeDynamicModal() {
  const b = document.getElementById('dynamicBackupModal');
  if (b) b.remove();
}

function triggerDownloadBackupFile() {
  const backupData = {
    appName: 'OCS LONG AT',
    version: '4.0.0',
    exportDate: new Date().toISOString(),
    totalProfiles: profiles.length,
    profiles: profiles
  };

  const jsonStr = JSON.stringify(backupData, null, 2);
  const blob = new Blob([jsonStr], { type: 'application/json' });
  const url = URL.createObjectURL(blob);

  const a = document.createElement('a');
  const dateTag = new Date().toISOString().slice(0, 10);
  a.download = `OCS_LONG_AT_Backup_${dateTag}.json`;
  a.href = url;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  URL.revokeObjectURL(url);

  alert(`✅ Đã xuất file sao lưu thành công!`);
}

function handleRestoreFileSelected(event) {
  const file = event.target.files[0];
  if (!file) return;

  const reader = new FileReader();
  reader.onload = function(e) {
    try {
      const data = JSON.parse(e.target.result);
      if (data && Array.isArray(data.profiles)) {
        profiles = data.profiles;
        saveLocalData();
        closeDynamicModal();
        alert(`🎉 Phục hồi thành công ${profiles.length} profiles!`);
      }
    } catch (err) {
      alert('❌ Lỗi file: ' + err.message);
    }
  };
  reader.readAsText(file);
}

// Clock in iOS Status Bar
function updateClock() {
  const now = new Date();
  const hrs = String(now.getHours()).padStart(2, '0');
  const mins = String(now.getMinutes()).padStart(2, '0');
  const el = document.getElementById('currentTime');
  if (el) el.innerText = `${hrs}:${mins}`;
}

// Boot OCS LONG AT
window.onload = function() {
  initLocalData();
  updateClock();
  setInterval(updateClock, 10000);
  renderGroupShortcutsGrid();
};
