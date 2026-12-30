<?php
require_once __DIR__ . '/AdminAuth.php';
lc_admin_require_auth(false, false);

$__sbCurrent = basename((string)($_SERVER['PHP_SELF'] ?? 'dashboard.php'));
$__sbIsAdmin = (($_SESSION['stype'] ?? '') === 'Admin');

$__sbCan = function (string $permKey, ?string $action = null) use ($__sbIsAdmin, $__lcStaffPerms): bool {
    if ($__sbIsAdmin) {
        return true;
    }
    $list = $__lcStaffPerms[$permKey] ?? array();
    if (empty($list)) {
        return false;
    }
    if ($action === null) {
        return true;
    }
    return in_array($action, $list, true);
};

$__sbLink = function (string $href, string $icon, string $label, string $badge = '', string $badgeClass = 'bg-danger') use ($__sbCurrent): void {
    $active = ($__sbCurrent === $href) ? ' lc-sb-active' : '';
    echo '<li class="lc-sb-item">';
    echo '<a class="lc-sb-link' . $active . '" href="' . lc_h($href) . '" title="' . lc_h($label) . '">';
    echo '<span class="lc-sb-ico"><i class="fa-solid ' . lc_h($icon) . '"></i></span>';
    echo '<span class="lc-sb-txt">' . lc_h($label) . '</span>';
    if ($badge !== '' && $badge !== '0') {
        echo '<span class="badge ' . lc_h($badgeClass) . ' lc-sb-badge">' . lc_h($badge) . '</span>';
    }
    echo '</a></li>';
};

$__sbGroup = function (string $icon, string $label, array $children) use ($__sbCurrent): void {
    if (empty($children)) {
        return;
    }
    $isOpen = false;
    foreach ($children as $child) {
        if ($__sbCurrent === $child['href']) {
            $isOpen = true;
            break;
        }
    }
    echo '<li class="lc-sb-item lc-sb-has-sub' . ($isOpen ? ' lc-sb-open' : '') . '">';
    echo '<a class="lc-sb-link lc-sb-toggle" href="javascript:void(0)" title="' . lc_h($label) . '">';
    echo '<span class="lc-sb-ico"><i class="fa-solid ' . lc_h($icon) . '"></i></span>';
    echo '<span class="lc-sb-txt">' . lc_h($label) . '</span>';
    echo '<i class="fa-solid fa-chevron-right lc-sb-chev"></i>';
    echo '</a>';
    echo '<ul class="lc-sb-sub" style="' . ($isOpen ? 'display:block;' : 'display:none;') . '">';
    foreach ($children as $child) {
        $subActive = ($__sbCurrent === $child['href']) ? ' lc-sb-sub-active' : '';
        echo '<li><a class="lc-sb-sublink' . $subActive . '" href="' . lc_h($child['href']) . '">' . lc_h($child['label']) . '</a></li>';
    }
    echo '</ul></li>';
};

// Lightweight live badge counters for urgent queues
$__sbPendingSelfies = 0;
$__sbPendingReports = 0;
$__sbPendingPayouts = 0;
try {
    if ($dating instanceof mysqli && !$dating->connect_errno) {
        $rS = $dating->query("SELECT COUNT(*) AS c FROM tbl_user WHERE is_verify = 1");
        if ($rS && ($row = $rS->fetch_assoc())) $__sbPendingSelfies = (int)$row['c'];
        $rR = $dating->query("SELECT COUNT(*) AS c FROM report WHERE COALESCE(status,'pending') = 'pending'");
        if ($rR && ($row = $rR->fetch_assoc())) $__sbPendingReports = (int)$row['c'];
        $rP = $dating->query("SELECT COUNT(*) AS c FROM payout_setting WHERE LOWER(status) = 'pending'");
        if ($rP && ($row = $rP->fetch_assoc())) $__sbPendingPayouts = (int)$row['c'];
    }
} catch (Throwable $ignore) {}
?>
<style>
  /* LoveCloud Admin Sidebar: Desktop = 260px expanded / 72px icon-rail collapsed; Mobile (<992px) = slide-over drawer */
  .lc-nav-menu-btn {
    width: 38px;
    height: 38px;
    border-radius: 10px;
    border: 1px solid rgba(92, 97, 242, 0.22);
    background: rgba(92, 97, 242, 0.08);
    color: #5c61f2;
    display: inline-flex !important;
    align-items: center;
    justify-content: center;
    font-size: 16px;
    cursor: pointer;
    transition: background 0.15s ease;
  }
  .lc-nav-menu-btn:hover {
    background: rgba(92, 97, 242, 0.18);
  }
  body.dark-only .lc-nav-menu-btn {
    background: rgba(255, 255, 255, 0.08);
    border-color: rgba(255, 255, 255, 0.14);
    color: #ffffff;
  }
  .page-wrapper.compact-wrapper .page-header .header-logo-wrapper {
    display: flex !important;
    align-items: center !important;
    width: auto !important;
    visibility: visible !important;
    opacity: 1 !important;
  }
  .page-wrapper.compact-wrapper .page-header .logo-header-main {
    display: none !important;
  }

  .sidebar-wrapper {
    background: #181726 !important;
    width: 260px !important;
    position: fixed !important;
    top: 0;
    left: 0;
    bottom: 0;
    height: 100vh !important;
    z-index: 1045 !important;
    display: flex !important;
    flex-direction: column !important;
    overflow: hidden !important;
    transform: translateX(0) !important;
    visibility: visible !important;
    pointer-events: auto !important;
    transition: width 0.22s ease, transform 0.22s ease !important;
  }
  .page-wrapper.compact-wrapper .page-body-wrapper .page-body {
    margin-left: 260px !important;
    transition: margin-left 0.22s ease !important;
  }
  .page-wrapper.compact-wrapper .page-header {
    margin-left: 260px !important;
    width: calc(100% - 260px) !important;
    transition: margin-left 0.22s ease, width 0.22s ease !important;
  }

  /* Desktop collapsed state: slim 72px icon rail (always accessible, never lost!) */
  @media (min-width: 992px) {
    body.lc-sb-collapsed .sidebar-wrapper {
      width: 72px !important;
    }
    body.lc-sb-collapsed .page-wrapper.compact-wrapper .page-body-wrapper .page-body {
      margin-left: 72px !important;
    }
    body.lc-sb-collapsed .page-wrapper.compact-wrapper .page-header {
      margin-left: 72px !important;
      width: calc(100% - 72px) !important;
    }
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-section,
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-txt,
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-badge,
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-chev,
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-sub {
      display: none !important;
    }
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-header {
      justify-content: center !important;
      padding: 16px 10px 14px 10px !important;
    }
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-brand {
      display: flex !important;
    }
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-brand img {
      height: 30px !important;
      max-width: 44px !important;
      object-fit: cover !important;
      object-position: left center !important;
    }
    .sidebar-wrapper .lc-sb-close-btn {
      display: none !important;
    }
    body.lc-sb-collapsed .sidebar-wrapper .lc-sb-link {
      justify-content: center !important;
      padding: 11px 0 !important;
    }
  }

  /* Mobile / tablet (<992px): slide-over drawer with backdrop */
  .lc-sb-backdrop {
    display: none;
    position: fixed;
    inset: 0;
    background: rgba(0, 0, 0, 0.5);
    z-index: 1040;
    backdrop-filter: blur(2px);
  }
  @media (max-width: 991px) {
    .page-wrapper.compact-wrapper .page-body-wrapper .page-body,
    .page-wrapper.compact-wrapper .page-header {
      margin-left: 0 !important;
      width: 100% !important;
    }
    .sidebar-wrapper {
      transform: translateX(-100%) !important;
    }
    body.lc-sb-mobile-open .sidebar-wrapper {
      transform: translateX(0) !important;
    }
    body.lc-sb-mobile-open .lc-sb-backdrop {
      display: block !important;
    }
  }
  .sidebar-wrapper > div {
    display: flex;
    flex-direction: column;
    height: 100%;
    overflow: hidden;
  }
  .sidebar-wrapper .lc-sb-header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 16px 16px 14px 18px;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
    flex-shrink: 0;
    gap: 10px;
  }
  .sidebar-wrapper .lc-sb-brand {
    display: flex;
    align-items: center;
    gap: 10px;
    text-decoration: none;
    min-width: 0;
  }
  .sidebar-wrapper .lc-sb-brand img {
    height: 36px;
    width: auto;
    max-width: 170px;
    object-fit: contain;
    border-radius: 8px;
  }
  .sidebar-wrapper .lc-sb-brand-fallback {
    color: #fff;
    font-weight: 700;
    font-size: 17px;
    letter-spacing: 0.3px;
    white-space: nowrap;
  }
  .sidebar-wrapper .lc-sb-close-btn {
    width: 34px;
    height: 34px;
    border-radius: 9px;
    background: rgba(255, 255, 255, 0.09);
    border: none;
    color: #fff;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    cursor: pointer;
    flex-shrink: 0;
    transition: background 0.15s ease;
  }
  .sidebar-wrapper .lc-sb-close-btn:hover {
    background: rgba(255, 255, 255, 0.18);
  }
  .sidebar-wrapper .lc-sb-scroll {
    flex: 1 1 auto;
    overflow-y: auto;
    overflow-x: hidden;
    padding: 10px 12px 24px 12px;
  }
  .sidebar-wrapper .lc-sb-scroll::-webkit-scrollbar {
    width: 5px;
  }
  .sidebar-wrapper .lc-sb-scroll::-webkit-scrollbar-thumb {
    background: rgba(255, 255, 255, 0.16);
    border-radius: 6px;
  }
  .sidebar-wrapper .lc-sb-section {
    color: rgba(255, 255, 255, 0.42);
    font-size: 10.5px;
    font-weight: 700;
    letter-spacing: 0.9px;
    text-transform: uppercase;
    padding: 14px 10px 6px 10px;
    list-style: none;
  }
  .sidebar-wrapper .lc-sb-list {
    list-style: none;
    margin: 0;
    padding: 0;
  }
  .sidebar-wrapper .lc-sb-item {
    list-style: none;
    margin-bottom: 3px;
  }
  .sidebar-wrapper .lc-sb-link {
    display: flex !important;
    align-items: center !important;
    gap: 11px !important;
    padding: 9px 12px !important;
    border-radius: 10px !important;
    color: rgba(255, 255, 255, 0.84) !important;
    text-decoration: none !important;
    font-size: 13.5px !important;
    font-weight: 500 !important;
    line-height: 1.25 !important;
    transition: background 0.15s ease, color 0.15s ease;
  }
  .sidebar-wrapper .lc-sb-link:hover {
    background: rgba(255, 255, 255, 0.08) !important;
    color: #ffffff !important;
  }
  .sidebar-wrapper .lc-sb-link.lc-sb-active {
    background: linear-gradient(90deg, rgba(255, 75, 110, 0.28), rgba(150, 16, 255, 0.24)) !important;
    color: #ffffff !important;
    font-weight: 600 !important;
    box-shadow: inset 3px 0 0 #ff4b6e;
  }
  .sidebar-wrapper .lc-sb-ico {
    width: 20px;
    min-width: 20px;
    text-align: center;
    font-size: 15px;
    color: rgba(255, 255, 255, 0.9);
    display: inline-flex;
    align-items: center;
    justify-content: center;
  }
  .sidebar-wrapper .lc-sb-txt {
    flex: 1 1 auto;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .sidebar-wrapper .lc-sb-badge {
    min-width: 22px !important;
    height: 20px !important;
    padding: 0 7px !important;
    border-radius: 999px !important;
    font-size: 11px !important;
    font-weight: 700 !important;
    line-height: 20px !important;
    display: inline-flex !important;
    align-items: center !important;
    justify-content: center !important;
    flex-shrink: 0 !important;
  }
  .sidebar-wrapper .lc-sb-chev {
    font-size: 11px;
    color: rgba(255, 255, 255, 0.5);
    transition: transform 0.18s ease;
    margin-left: auto;
  }
  .sidebar-wrapper .lc-sb-open > .lc-sb-link .lc-sb-chev {
    transform: rotate(90deg);
    color: #fff;
  }
  .sidebar-wrapper .lc-sb-sub {
    list-style: none;
    margin: 2px 0 6px 0;
    padding: 2px 0 2px 34px;
  }
  .sidebar-wrapper .lc-sb-sub li {
    list-style: none;
    margin-bottom: 2px;
  }
  .sidebar-wrapper .lc-sb-sublink {
    display: block;
    padding: 6px 10px;
    border-radius: 7px;
    color: rgba(255, 255, 255, 0.68) !important;
    text-decoration: none !important;
    font-size: 12.8px;
    transition: color 0.15s ease, background 0.15s ease;
  }
  .sidebar-wrapper .lc-sb-sublink:hover {
    color: #ffffff !important;
    background: rgba(255, 255, 255, 0.06);
  }
  .sidebar-wrapper .lc-sb-sublink.lc-sb-sub-active {
    color: #ff6b86 !important;
    font-weight: 600;
    background: rgba(255, 75, 110, 0.1);
  }
  /* Hide legacy template stray arrows if injected by sidebar-menu.js */
  .sidebar-wrapper .left-arrow,
  .sidebar-wrapper .right-arrow,
  .sidebar-wrapper .back-btn,
  .sidebar-wrapper .logo-icon-wrapper {
    display: none !important;
  }
</style>

<div class="sidebar-wrapper">
  <div>
    <div class="lc-sb-header">
      <a class="lc-sb-brand" href="dashboard.php">
        <?php if (!empty($set['weblogo'])): ?>
          <img src="<?php echo lc_h($set['weblogo']); ?>" alt="<?php echo lc_h($set['webname'] ?? 'LoveCloud'); ?>">
        <?php else: ?>
          <span class="lc-sb-brand-fallback"><?php echo lc_h($set['webname'] ?? 'LoveCloud'); ?></span>
        <?php endif; ?>
      </a>
      <button type="button" class="lc-sb-close-btn" id="lcSidebarCollapseBtn" title="Close menu" aria-label="Close menu">
        <i class="fa-solid fa-xmark"></i>
      </button>
    </div>

    <nav class="lc-sb-scroll" aria-label="Admin Navigation">
      <ul class="lc-sb-list">
        <li class="lc-sb-section">Overview</li>
        <?php $__sbLink('dashboard.php', 'fa-house', $lang['Dashboard'] ?? 'Dashboard'); ?>

        <li class="lc-sb-section">Users &amp; Moderation</li>
        <?php
        if ($__sbCan('ulist', 'Read')) {
            $__sbLink('userlist.php', 'fa-users', $lang['User_List'] ?? 'User List');
            $__sbLink('selfie_verification.php', 'fa-user-check', 'Selfie Verification', (string)$__sbPendingSelfies, 'bg-warning text-dark');
        }
        if ($__sbCan('report', 'Read')) {
            $__sbLink('list_report.php', 'fa-shield-halved', $lang['Report_List'] ?? 'Report List', (string)$__sbPendingReports, 'bg-danger');
        }
        if ($__sbCan('fakeuser', 'Write') || $__sbCan('fakeuser', 'Read')) {
            $__sbLink('fake_user.php', 'fa-robot', $lang['Fake_User_Generator'] ?? 'Fake User Generator');
        }
        if ($__sbCan('notification', 'Write') || $__sbCan('notification', 'Read')) {
            $__sbLink('push_notification.php', 'fa-bell', $lang['Push_Notification'] ?? 'Push Notification');
        }
        ?>

        <li class="lc-sb-section">Finance &amp; Payments</li>
        <?php
        if ($__sbIsAdmin || $__sbCan('plist', 'Read') || $__sbCan('plan', 'Read')) {
            $__sbLink('revenue.php', 'fa-chart-line', 'Revenue & Orders');
        }
        if ($__sbIsAdmin) {
            $__sbLink('razorpay_settings.php', 'fa-bolt', 'Razorpay Live Switch');
        }
        if ($__sbCan('plist', 'Read')) {
            $__sbLink('paymentlist.php', 'fa-credit-card', $lang['Payment_List'] ?? 'Payment Gateways');
        }
        if ($__sbCan('payout', 'Read')) {
            $__sbLink('list_payout.php', 'fa-money-bill-transfer', $lang['Payout_List'] ?? 'Payout List', (string)$__sbPendingPayouts, 'bg-primary');
        }

        $planSubs = array();
        if ($__sbCan('plan', 'Write')) $planSubs[] = array('href' => 'add_plan.php', 'label' => $lang['Add_Plan'] ?? 'Add Plan');
        if ($__sbCan('plan', 'Read')) $planSubs[] = array('href' => 'list_plan.php', 'label' => $lang['List_Plan'] ?? 'List Plans');
        $__sbGroup('fa-crown', $lang['Plan'] ?? 'Membership Plans', $planSubs);

        $pkgSubs = array();
        if ($__sbCan('package', 'Write')) $pkgSubs[] = array('href' => 'add_package.php', 'label' => $lang['Add_Package'] ?? 'Add Package');
        if ($__sbCan('package', 'Read')) $pkgSubs[] = array('href' => 'list_package.php', 'label' => $lang['List_Package'] ?? 'List Packages');
        $__sbGroup('fa-coins', $lang['Package'] ?? 'Coin Packages', $pkgSubs);

        $giftSubs = array();
        if ($__sbCan('gift', 'Write')) $giftSubs[] = array('href' => 'add_gift.php', 'label' => $lang['Add_Gift'] ?? 'Add Gift');
        if ($__sbCan('gift', 'Read')) $giftSubs[] = array('href' => 'list_gift.php', 'label' => $lang['List_Gift'] ?? 'List Gifts');
        $__sbGroup('fa-gift', $lang['Gift'] ?? 'Gifts', $giftSubs);
        ?>

        <li class="lc-sb-section">App Catalog</li>
        <?php
        $intSubs = array();
        if ($__sbCan('interest', 'Write')) $intSubs[] = array('href' => 'add_interest.php', 'label' => $lang['Add_Interest'] ?? 'Add Interest');
        if ($__sbCan('interest', 'Read')) $intSubs[] = array('href' => 'list_interest.php', 'label' => $lang['List_Interest'] ?? 'List Interests');
        $__sbGroup('fa-heart', $lang['Interest'] ?? 'Interests', $intSubs);

        $langSubs = array();
        if ($__sbCan('language', 'Write')) $langSubs[] = array('href' => 'add_language.php', 'label' => $lang['Add_Language'] ?? 'Add Language');
        if ($__sbCan('language', 'Read')) $langSubs[] = array('href' => 'list_language.php', 'label' => $lang['List_Language'] ?? 'List Languages');
        $__sbGroup('fa-language', $lang['Language'] ?? 'Languages', $langSubs);

        $relSubs = array();
        if ($__sbCan('religion', 'Write')) $relSubs[] = array('href' => 'add_religion.php', 'label' => $lang['Add_Religion'] ?? 'Add Religion');
        if ($__sbCan('religion', 'Read')) $relSubs[] = array('href' => 'list_religion.php', 'label' => $lang['List_Religion'] ?? 'List Religions');
        $__sbGroup('fa-hands-praying', $lang['Religion'] ?? 'Religions', $relSubs);

        $goalSubs = array();
        if ($__sbCan('rgoal', 'Write')) $goalSubs[] = array('href' => 'add_goal.php', 'label' => $lang['Add_Relation_Goal'] ?? 'Add Goal');
        if ($__sbCan('rgoal', 'Read')) $goalSubs[] = array('href' => 'list_goal.php', 'label' => $lang['List_Relation_Goal'] ?? 'List Goals');
        $__sbGroup('fa-bullseye', $lang['Relation_Goal'] ?? 'Relation Goals', $goalSubs);

        $faqSubs = array();
        if ($__sbCan('faq', 'Write')) $faqSubs[] = array('href' => 'add_faq.php', 'label' => $lang['Add_FAQ'] ?? 'Add FAQ');
        if ($__sbCan('faq', 'Read')) $faqSubs[] = array('href' => 'list_faq.php', 'label' => $lang['List_FAQ'] ?? 'List FAQs');
        $__sbGroup('fa-circle-question', $lang['FAQ'] ?? 'FAQ', $faqSubs);

        $pageSubs = array();
        if ($__sbCan('page', 'Write')) $pageSubs[] = array('href' => 'add_page.php', 'label' => $lang['Add_Page'] ?? 'Add Page');
        if ($__sbCan('page', 'Read')) $pageSubs[] = array('href' => 'list_page.php', 'label' => $lang['List_Page'] ?? 'List Pages');
        $__sbGroup('fa-file-lines', $lang['Page'] ?? 'Legal Pages', $pageSubs);
        ?>

        <?php if ($__sbIsAdmin): ?>
        <li class="lc-sb-section">System</li>
        <?php
        $__sbGroup('fa-user-shield', $lang['Staff'] ?? 'Staff Managers', array(
            array('href' => 'add_staff.php', 'label' => $lang['Add_Staff'] ?? 'Add Staff'),
            array('href' => 'list_staff.php', 'label' => $lang['List_Staff'] ?? 'List Staff'),
        ));
        $__sbLink('setting.php', 'fa-gear', $lang['Settings'] ?? 'Settings');
        $__sbLink('profile.php', 'fa-user-gear', $lang['Account'] ?? 'Admin Account');
        ?>
        <?php endif; ?>

        <li class="lc-sb-item mt-2 pt-2" style="border-top: 1px solid rgba(255,255,255,0.08);">
          <a class="lc-sb-link text-danger" href="logout.php">
            <span class="lc-sb-ico text-danger"><i class="fa-solid fa-right-from-bracket"></i></span>
            <span class="lc-sb-txt text-danger"><?php echo lc_h($lang['Log_out'] ?? 'Log Out'); ?></span>
          </a>
        </li>
      </ul>
    </nav>
  </div>
</div>
<div class="lc-sb-backdrop" id="lcSidebarBackdrop"></div>
<script>
  document.addEventListener('DOMContentLoaded', function() {
    var STORAGE_KEY = 'lc_admin_sb_collapsed';

    // Remove legacy sidebar-menu.js `close_icon` interference on desktop
    function clearLegacyClasses() {
      document.querySelectorAll('.sidebar-wrapper, .page-header').forEach(function(el) {
        el.classList.remove('close_icon');
      });
    }
    clearLegacyClasses();
    setTimeout(clearLegacyClasses, 100);
    window.addEventListener('resize', clearLegacyClasses);

    // Restore user's explicit desktop collapse preference (open by default!)
    if (window.innerWidth >= 992 && localStorage.getItem(STORAGE_KEY) === '1') {
      document.body.classList.add('lc-sb-collapsed');
    }

    function toggleAdminSidebar() {
      if (window.innerWidth < 992) {
        document.body.classList.toggle('lc-sb-mobile-open');
      } else {
        var collapsed = document.body.classList.toggle('lc-sb-collapsed');
        try { localStorage.setItem(STORAGE_KEY, collapsed ? '1' : '0'); } catch (_) {}
      }
    }

    var sbBtn = document.getElementById('lcSidebarCollapseBtn');
    var navBtn = document.getElementById('lcNavbarSidebarToggle');
    var backdrop = document.getElementById('lcSidebarBackdrop');
    if (sbBtn) sbBtn.addEventListener('click', toggleAdminSidebar);
    if (navBtn) navBtn.addEventListener('click', toggleAdminSidebar);
    if (backdrop) backdrop.addEventListener('click', function() {
      document.body.classList.remove('lc-sb-mobile-open');
    });

    // Submenu accordion toggle (clicking a group while collapsed expands the rail first!)
    document.querySelectorAll('.lc-sb-toggle').forEach(function(toggle) {
      toggle.addEventListener('click', function(e) {
        e.preventDefault();
        if (window.innerWidth >= 992 && document.body.classList.contains('lc-sb-collapsed')) {
          document.body.classList.remove('lc-sb-collapsed');
          try { localStorage.setItem(STORAGE_KEY, '0'); } catch (_) {}
        }
        var item = toggle.closest('.lc-sb-has-sub');
        var sub = item ? item.querySelector('.lc-sb-sub') : null;
        if (!item || !sub) return;
        var isOpen = item.classList.contains('lc-sb-open');
        item.classList.toggle('lc-sb-open', !isOpen);
        sub.style.display = isOpen ? 'none' : 'block';
      });
    });
  });
</script>
