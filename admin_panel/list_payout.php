<?php
require 'inc/Header.php';
$isCompleteView = isset($_GET['payout']);
if ($isCompleteView) {
    if (($_SESSION['stype'] ?? '') === 'Staff' && !in_array('Update', $payout_per, true)) {
        http_response_code(401);
        require 'auth.php';
        exit();
    }
} else {
    if (($_SESSION['stype'] ?? '') === 'Staff' && !in_array('Read', $payout_per, true)) {
        http_response_code(401);
        require 'auth.php';
        exit();
    }
}

$canUpdate = (($_SESSION['stype'] ?? '') === 'Admin') || in_array('Update', $payout_per, true);
$tab = (string)($_GET['tab'] ?? 'pending');
if (!in_array($tab, array('pending', 'completed', 'rejected', 'all'), true)) {
    $tab = 'pending';
}

$counts = array('pending' => 0, 'completed' => 0, 'rejected' => 0, 'all' => 0, 'pending_amt' => 0.0);
$cRes = $dating->query("SELECT LOWER(status) AS st, COUNT(*) AS cnt, COALESCE(SUM(amt),0) AS tot FROM payout_setting GROUP BY LOWER(status)");
if ($cRes) {
    while ($c = $cRes->fetch_assoc()) {
        $st = (string)$c['st'];
        $cnt = (int)$c['cnt'];
        $counts['all'] += $cnt;
        if (isset($counts[$st])) $counts[$st] = $cnt;
        if ($st === 'pending') $counts['pending_amt'] = (float)$c['tot'];
    }
}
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
                  <h3><?php echo lc_h($lang['Payout_List_Management'] ?? 'Payout Requests'); ?></h3>
                  <p class="text-muted mb-0">Pending liability: <strong><?php echo number_format($counts['pending_amt'], 2) . ' ' . lc_h($set['currency'] ?? ''); ?></strong> (<?php echo $counts['pending']; ?> pending)</p>
                </div>
                <div class="col-sm-6 text-end">
                  <a href="revenue.php" class="btn btn-outline-primary btn-sm">Revenue &amp; Orders</a>
                </div>
              </div>
            </div>
          </div>

          <div class="container-fluid dashboard-default">
            <div class="row">
              <div class="col-sm-12">
                <div class="card">
                  <div class="card-body">
                    <?php if ($isCompleteView):
                      $payoutId = (int)$_GET['payout'];
                      $pStmt = $dating->prepare("SELECT p.*, u.name AS user_name, u.ccode, u.mobile FROM payout_setting p LEFT JOIN tbl_user u ON u.id = p.uid WHERE p.id = ? LIMIT 1");
                      $pStmt->bind_param('i', $payoutId);
                      $pStmt->execute();
                      $pData = $pStmt->get_result()->fetch_assoc();
                      $pStmt->close();
                    ?>
                      <?php if (!$pData): ?>
                        <div class="alert alert-danger">Payout request not found.</div>
                        <a href="list_payout.php" class="btn btn-secondary">Back to Payout List</a>
                      <?php else: ?>
                        <h5 class="mb-3">Complete Payout #<?php echo $payoutId; ?> — <?php echo lc_h($pData['user_name'] ?? ('User #' . $pData['uid'])); ?> (<?php echo number_format((float)$pData['amt'], 2) . ' ' . lc_h($set['currency'] ?? ''); ?>)</h5>
                        <form class="form" method="post" enctype="multipart/form-data">
                          <input type="hidden" name="_csrf" value="<?php echo lc_h($__lcCsrfToken); ?>"/>
                          <input type="hidden" name="type" value="com_payout"/>
                          <input type="hidden" name="payout_id" value="<?php echo $payoutId; ?>"/>
                          <div class="form-group mb-3">
                            <label class="fw-bold"><?php echo lc_h($lang['Payout_Image'] ?? 'Transfer Receipt Image'); ?> <span class="text-danger">*</span></label>
                            <input type="file" class="form-control" name="cat_img" accept="image/jpeg,image/png,image/webp" required>
                          </div>
                          <div class="form-group mb-3">
                            <label class="fw-bold">Transfer Reference / Admin Note (Optional)</label>
                            <input type="text" class="form-control" name="admin_note" placeholder="e.g., UTR / IMPS reference number">
                          </div>
                          <div class="d-flex gap-2">
                            <button type="submit" class="btn btn-success"><i class="fa-solid fa-check me-1"></i> Mark Payout Completed</button>
                            <a href="list_payout.php" class="btn btn-outline-secondary">Cancel</a>
                          </div>
                        </form>
                      <?php endif; ?>
                    <?php else: ?>
                      <ul class="nav nav-pills mb-3">
                        <li class="nav-item"><a class="nav-link <?php echo $tab === 'pending' ? 'active' : ''; ?>" href="list_payout.php?tab=pending">Pending <span class="badge bg-warning text-dark ms-1"><?php echo $counts['pending']; ?></span></a></li>
                        <li class="nav-item"><a class="nav-link <?php echo $tab === 'completed' ? 'active' : ''; ?>" href="list_payout.php?tab=completed">Completed <span class="badge bg-success ms-1"><?php echo $counts['completed']; ?></span></a></li>
                        <li class="nav-item"><a class="nav-link <?php echo $tab === 'rejected' ? 'active' : ''; ?>" href="list_payout.php?tab=rejected">Rejected <span class="badge bg-danger ms-1"><?php echo $counts['rejected']; ?></span></a></li>
                        <li class="nav-item"><a class="nav-link <?php echo $tab === 'all' ? 'active' : ''; ?>" href="list_payout.php?tab=all">All <span class="badge bg-secondary ms-1"><?php echo $counts['all']; ?></span></a></li>
                      </ul>

                      <?php
                      $where = ($tab === 'all') ? '1=1' : 'LOWER(p.status) = ?';
                      $sql = "SELECT p.*, u.name AS user_name, u.ccode, u.mobile
                              FROM payout_setting p
                              LEFT JOIN tbl_user u ON u.id = p.uid
                              WHERE {$where}
                              ORDER BY p.id DESC
                              LIMIT 250";
                      $stmt = $dating->prepare($sql);
                      if ($tab !== 'all') {
                          $stmt->bind_param('s', $tab);
                      }
                      $stmt->execute();
                      $payouts = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
                      $stmt->close();
                      ?>

                      <div class="table-responsive">
                        <table class="table table-hover align-middle" id="basic-1">
                          <thead>
                            <tr>
                              <th>#</th>
                              <th>Amount / Coins</th>
                              <th>User</th>
                              <th>Transfer Details</th>
                              <th>Method</th>
                              <th>Proof / Note</th>
                              <th>Status</th>
                              <?php if ($canUpdate): ?><th>Actions</th><?php endif; ?>
                            </tr>
                          </thead>
                          <tbody>
                            <?php if (empty($payouts)): ?>
                              <tr><td colspan="8" class="text-center text-muted py-4">No payout requests in this queue.</td></tr>
                            <?php else: ?>
                              <?php foreach ($payouts as $row):
                                $st = strtolower((string)$row['status']);
                                $rType = (string)$row['r_type'];
                              ?>
                              <tr>
                                <td>#<?php echo (int)$row['id']; ?></td>
                                <td>
                                  <div class="fw-bold"><?php echo number_format((float)$row['amt'], 2) . ' ' . lc_h($set['currency'] ?? ''); ?></div>
                                  <div class="small text-muted"><?php echo (float)$row['coin']; ?> coins</div>
                                </td>
                                <td>
                                  <a href="user_info.php?user_id=<?php echo (int)$row['uid']; ?>"><?php echo lc_h($row['user_name'] ?? ('User #' . (int)$row['uid'])); ?></a>
                                  <div class="small text-muted"><?php echo lc_h(($row['ccode'] ?? '') . ($row['mobile'] ?? '')); ?></div>
                                </td>
                                <td class="small">
                                  <?php if ($rType === 'UPI'): ?>
                                    <strong>UPI:</strong> <?php echo lc_h($row['upi_id']); ?>
                                  <?php elseif ($rType === 'BANK Transfer' || $rType === 'BANK_Transfer'): ?>
                                    <div><strong>Bank:</strong> <?php echo lc_h($row['bank_name']); ?></div>
                                    <div><strong>A/C:</strong> <?php echo lc_h($row['acc_number']); ?></div>
                                    <div><strong>Name:</strong> <?php echo lc_h($row['acc_name'] ?? ''); ?></div>
                                    <div><strong>IFSC:</strong> <?php echo lc_h($row['ifsc_code'] ?? ''); ?></div>
                                  <?php else: ?>
                                    <strong>PayPal:</strong> <?php echo lc_h($row['paypal_id']); ?>
                                  <?php endif; ?>
                                </td>
                                <td><span class="badge bg-light text-dark border"><?php echo lc_h($rType); ?></span></td>
                                <td class="small">
                                  <?php if (!empty($row['proof'])): ?>
                                    <a href="<?php echo lc_h($row['proof']); ?>" target="_blank" rel="noopener">
                                      <img src="<?php echo lc_h($row['proof']); ?>" alt="Proof" class="rounded border" style="width:52px;height:52px;object-fit:cover;">
                                    </a>
                                  <?php endif; ?>
                                  <?php if (!empty($row['admin_note'])): ?>
                                    <div class="text-muted mt-1"><?php echo lc_h($row['admin_note']); ?></div>
                                  <?php endif; ?>
                                </td>
                                <td>
                                  <?php if ($st === 'completed'): ?>
                                    <span class="badge bg-success">Completed</span>
                                  <?php elseif ($st === 'rejected'): ?>
                                    <span class="badge bg-danger">Rejected (Refunded)</span>
                                  <?php else: ?>
                                    <span class="badge bg-warning text-dark">Pending</span>
                                  <?php endif; ?>
                                </td>
                                <?php if ($canUpdate): ?>
                                <td class="text-nowrap">
                                  <?php if ($st === 'pending'): ?>
                                    <a href="list_payout.php?payout=<?php echo (int)$row['id']; ?>" class="btn btn-success btn-xs">Complete</a>
                                    <button type="button" class="btn btn-danger btn-xs drop"
                                      data-type="reject_payout"
                                      data-id="<?php echo (int)$row['id']; ?>"
                                      data-prompt-note="1"
                                      data-prompt-label="Reason for rejecting payout (coins will be refunded automatically):">
                                      Reject &amp; Refund
                                    </button>
                                  <?php else: ?>
                                    <span class="small text-muted">Closed</span>
                                  <?php endif; ?>
                                </td>
                                <?php endif; ?>
                              </tr>
                              <?php endforeach; ?>
                            <?php endif; ?>
                          </tbody>
                        </table>
                      </div>
                    <?php endif; ?>
                  </div>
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
