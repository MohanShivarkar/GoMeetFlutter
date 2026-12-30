<?php
require 'inc/Header.php';
require_once __DIR__ . '/inc/RazorpayHelper.php';

if (($_SESSION['stype'] ?? '') === 'Staff' && !in_array('Read', $plist_per, true) && !in_array('Read', $plan_per, true)) {
    http_response_code(401);
    require 'auth.php';
    exit();
}

lc_razorpay_ensure_table($dating);
$creds = lc_razorpay_credentials($dating);
$currency = (string)($set['currency'] ?? '₹');

$statusFilter = (string)($_GET['status'] ?? 'all');
$purposeFilter = (string)($_GET['purpose'] ?? 'all');

// Summary KPIs
$kpi = array(
    'total_revenue' => 0.0,
    'today_revenue' => 0.0,
    'paid_orders' => 0,
    'active_subs' => 0,
    'pending_payout_amt' => 0.0,
    'pending_payout_cnt' => 0,
    'total_coins' => 0.0,
);

$r1 = $dating->query("SELECT
    COALESCE(SUM(CASE WHEN status='paid' THEN amount_display ELSE 0 END), 0) AS total_rev,
    COALESCE(SUM(CASE WHEN status='paid' AND DATE(COALESCE(paid_at, created_at)) = CURDATE() THEN amount_display ELSE 0 END), 0) AS today_rev,
    SUM(CASE WHEN status='paid' THEN 1 ELSE 0 END) AS paid_cnt
  FROM tbl_razorpay_orders");
if ($r1 && ($row = $r1->fetch_assoc())) {
    $kpi['total_revenue'] = (float)$row['total_rev'];
    $kpi['today_revenue'] = (float)$row['today_rev'];
    $kpi['paid_orders'] = (int)$row['paid_cnt'];
}

$r2 = $dating->query("SELECT
    SUM(CASE WHEN is_subscribe = 1 THEN 1 ELSE 0 END) AS active_subs,
    COALESCE(SUM(coin), 0) AS total_coins
  FROM tbl_user");
if ($r2 && ($row = $r2->fetch_assoc())) {
    $kpi['active_subs'] = (int)$row['active_subs'];
    $kpi['total_coins'] = (float)$row['total_coins'];
}

$r3 = $dating->query("SELECT COUNT(*) AS cnt, COALESCE(SUM(amt), 0) AS amt FROM payout_setting WHERE status='pending'");
if ($r3 && ($row = $r3->fetch_assoc())) {
    $kpi['pending_payout_cnt'] = (int)$row['cnt'];
    $kpi['pending_payout_amt'] = (float)$row['amt'];
}

$where = array('1=1');
$types = '';
$params = array();
if (in_array($statusFilter, array('paid', 'created', 'failed'), true)) {
    $where[] = 'o.status = ?';
    $types .= 's';
    $params[] = $statusFilter;
}
if (in_array($purposeFilter, array('plan', 'wallet', 'package'), true)) {
    $where[] = 'o.purpose = ?';
    $types .= 's';
    $params[] = $purposeFilter;
}

$sql = "SELECT o.*, u.name AS user_name, u.mobile AS user_mobile, u.ccode AS user_ccode
        FROM tbl_razorpay_orders o
        LEFT JOIN tbl_user u ON u.id = o.uid
        WHERE " . implode(' AND ', $where) . "
        ORDER BY o.id DESC
        LIMIT 250";
$stmt = $dating->prepare($sql);
if ($types !== '') {
    $stmt->bind_param($types, ...$params);
}
$stmt->execute();
$orders = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
$stmt->close();
?>
    <div class="page-wrapper compact-wrapper" id="pageWrapper">
      <?php require 'inc/Navbar.php'; ?>
      <div class="page-body-wrapper">
        <?php require 'inc/Sidebar.php'; ?>
        <div class="page-body">
          <div class="container-fluid">
            <div class="page-title">
              <div class="row align-items-center">
                <div class="col-sm-6">
                  <h3>Revenue, Plans, Coins &amp; Orders</h3>
                  <p class="text-muted mb-0">Live financial ledger backed by server-verified Razorpay orders.</p>
                </div>
                <div class="col-sm-6 text-end d-flex justify-content-end gap-2 flex-wrap">
                  <a href="list_plan.php" class="btn btn-outline-primary btn-sm">Plans</a>
                  <a href="list_package.php" class="btn btn-outline-warning btn-sm">Coin Packages</a>
                  <a href="list_payout.php" class="btn btn-outline-danger btn-sm">Payouts (<?php echo $kpi['pending_payout_cnt']; ?>)</a>
                  <?php if (($_SESSION['stype'] ?? '') === 'Admin'): ?>
                    <a href="razorpay_settings.php" class="btn btn-sm <?php echo $creds['mode'] === 'live' ? 'btn-success' : 'btn-dark'; ?>">
                      Razorpay: <?php echo strtoupper(lc_h($creds['mode'])); ?>
                    </a>
                  <?php endif; ?>
                </div>
              </div>
            </div>
          </div>

          <div class="container-fluid">
            <div class="row mb-3">
              <div class="col-sm-6 col-xl-3">
                <div class="card">
                  <div class="card-body">
                    <div class="text-muted small">Total Verified Revenue</div>
                    <h4 class="mt-1 mb-0 text-success"><?php echo lc_h($currency) . ' ' . number_format($kpi['total_revenue'], 2); ?></h4>
                    <div class="small text-muted mt-1"><?php echo $kpi['paid_orders']; ?> paid orders</div>
                  </div>
                </div>
              </div>
              <div class="col-sm-6 col-xl-3">
                <div class="card">
                  <div class="card-body">
                    <div class="text-muted small">Today's Revenue</div>
                    <h4 class="mt-1 mb-0"><?php echo lc_h($currency) . ' ' . number_format($kpi['today_revenue'], 2); ?></h4>
                    <div class="small text-muted mt-1">Server-verified captures</div>
                  </div>
                </div>
              </div>
              <div class="col-sm-6 col-xl-3">
                <div class="card">
                  <div class="card-body">
                    <div class="text-muted small">Active Premium Users</div>
                    <h4 class="mt-1 mb-0 text-primary"><?php echo $kpi['active_subs']; ?></h4>
                    <div class="small text-muted mt-1">Total Coins: <?php echo number_format($kpi['total_coins'], 0); ?></div>
                  </div>
                </div>
              </div>
              <div class="col-sm-6 col-xl-3">
                <div class="card">
                  <div class="card-body">
                    <div class="text-muted small">Pending Payouts</div>
                    <h4 class="mt-1 mb-0 text-danger"><?php echo lc_h($currency) . ' ' . number_format($kpi['pending_payout_amt'], 2); ?></h4>
                    <div class="small text-muted mt-1"><?php echo $kpi['pending_payout_cnt']; ?> requests awaiting review</div>
                  </div>
                </div>
              </div>
            </div>

            <!-- Filter Bar -->
            <div class="card mb-3">
              <div class="card-body py-3">
                <form method="GET" action="revenue.php" class="row g-2 align-items-center">
                  <div class="col-md-4">
                    <select name="status" class="form-control">
                      <option value="all" <?php echo $statusFilter === 'all' ? 'selected' : ''; ?>>All Order Statuses</option>
                      <option value="paid" <?php echo $statusFilter === 'paid' ? 'selected' : ''; ?>>Paid / Captured</option>
                      <option value="created" <?php echo $statusFilter === 'created' ? 'selected' : ''; ?>>Created (Unpaid)</option>
                      <option value="failed" <?php echo $statusFilter === 'failed' ? 'selected' : ''; ?>>Failed</option>
                    </select>
                  </div>
                  <div class="col-md-4">
                    <select name="purpose" class="form-control">
                      <option value="all" <?php echo $purposeFilter === 'all' ? 'selected' : ''; ?>>All Purposes</option>
                      <option value="plan" <?php echo $purposeFilter === 'plan' ? 'selected' : ''; ?>>Membership Plans</option>
                      <option value="package" <?php echo $purposeFilter === 'package' ? 'selected' : ''; ?>>Coin Packages</option>
                      <option value="wallet" <?php echo $purposeFilter === 'wallet' ? 'selected' : ''; ?>>Wallet Top-Ups</option>
                    </select>
                  </div>
                  <div class="col-md-4 d-flex gap-2">
                    <button type="submit" class="btn btn-primary flex-grow-1">Apply Filter</button>
                    <a href="revenue.php" class="btn btn-outline-secondary">Reset</a>
                  </div>
                </form>
              </div>
            </div>

            <div class="card">
              <div class="card-header"><h5 class="mb-0">Razorpay Orders Ledger</h5></div>
              <div class="card-body">
                <div class="table-responsive">
                  <table class="table table-hover align-middle" id="basic-1">
                    <thead>
                      <tr>
                        <th>#</th>
                        <th>Order ID / Payment ID</th>
                        <th>User</th>
                        <th>Purpose</th>
                        <th>Amount</th>
                        <th>Status</th>
                        <th>Created / Paid</th>
                      </tr>
                    </thead>
                    <tbody>
                      <?php if (empty($orders)): ?>
                        <tr><td colspan="7" class="text-center text-muted py-4">No Razorpay orders match this filter.</td></tr>
                      <?php else: ?>
                        <?php foreach ($orders as $o): ?>
                        <tr>
                          <td>#<?php echo (int)$o['id']; ?></td>
                          <td class="font-monospace small">
                            <div><strong><?php echo lc_h($o['order_id']); ?></strong></div>
                            <?php if (!empty($o['payment_id'])): ?>
                              <div class="text-success"><?php echo lc_h($o['payment_id']); ?></div>
                            <?php endif; ?>
                          </td>
                          <td>
                            <a href="user_info.php?user_id=<?php echo (int)$o['uid']; ?>"><?php echo lc_h($o['user_name'] ?? ('User #' . (int)$o['uid'])); ?></a>
                            <div class="small text-muted"><?php echo lc_h(($o['user_ccode'] ?? '') . ($o['user_mobile'] ?? '')); ?></div>
                          </td>
                          <td><span class="badge bg-info text-dark text-uppercase"><?php echo lc_h($o['purpose']); ?></span></td>
                          <td class="fw-bold">
                            <?php echo lc_h($o['currency']) . ' ' . number_format((float)$o['amount_display'], 2); ?>
                            <?php if ((float)$o['wallet_used'] > 0): ?>
                              <div class="small text-muted">+ Wallet <?php echo number_format((float)$o['wallet_used'], 2); ?></div>
                            <?php endif; ?>
                          </td>
                          <td>
                            <?php if ($o['status'] === 'paid'): ?>
                              <span class="badge bg-success">Paid</span>
                            <?php elseif ($o['status'] === 'created'): ?>
                              <span class="badge bg-warning text-dark">Created</span>
                            <?php else: ?>
                              <span class="badge bg-danger"><?php echo lc_h(ucfirst((string)$o['status'])); ?></span>
                            <?php endif; ?>
                          </td>
                          <td class="small text-nowrap">
                            <div><?php echo lc_h($o['created_at']); ?></div>
                            <?php if (!empty($o['paid_at'])): ?>
                              <div class="text-success">Paid: <?php echo lc_h($o['paid_at']); ?></div>
                            <?php endif; ?>
                          </td>
                        </tr>
                        <?php endforeach; ?>
                      <?php endif; ?>
                    </tbody>
                  </table>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    <?php require 'inc/Footer.php'; ?>
  </body>
</html>
