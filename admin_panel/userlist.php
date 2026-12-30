<?php
require 'inc/Header.php';
if (($_SESSION['stype'] ?? '') === 'Staff' && !in_array('Read', $ulist_per, true)) {
    http_response_code(401);
    require 'auth.php';
    exit();
}

$canUpdate = (($_SESSION['stype'] ?? '') === 'Admin') || in_array('Update', $ulist_per, true);
$canWallet = (($_SESSION['stype'] ?? '') === 'Admin') || in_array('Update', $wallet_per, true);
$canCoin = (($_SESSION['stype'] ?? '') === 'Admin') || in_array('Update', $coin_per, true);

$filter = (string)($_GET['filter'] ?? 'all');
$q = trim((string)($_GET['q'] ?? ''));

$where = array('1=1');
$types = '';
$params = array();

if ($filter === 'active') {
    $where[] = 'u.status = 1';
} elseif ($filter === 'suspended') {
    $where[] = 'u.status = 0';
} elseif ($filter === 'subscribed') {
    $where[] = 'u.is_subscribe = 1';
} elseif ($filter === 'pending_verify') {
    $where[] = 'u.is_verify = 1';
} elseif ($filter === 'verified') {
    $where[] = 'u.is_verify = 2';
}

if ($q !== '') {
    $where[] = '(u.name LIKE ? OR u.email LIKE ? OR u.mobile LIKE ? OR CAST(u.id AS CHAR) = ?)';
    $like = '%' . $q . '%';
    $types .= 'ssss';
    $params[] = $like;
    $params[] = $like;
    $params[] = $like;
    $params[] = $q;
}

$sql = "SELECT u.*, p.title AS plan_title
        FROM tbl_user u
        LEFT JOIN tbl_plan p ON p.id = u.plan_id
        WHERE " . implode(' AND ', $where) . "
        ORDER BY u.id DESC
        LIMIT 300";

$stmt = $dating->prepare($sql);
if ($types !== '') {
    $stmt->bind_param($types, ...$params);
}
$stmt->execute();
$rows = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
$stmt->close();

$stats = array('total' => 0, 'active' => 0, 'suspended' => 0, 'pending_verify' => 0, 'verified' => 0);
$sRes = $dating->query("SELECT
    COUNT(*) AS total,
    SUM(CASE WHEN status = 1 THEN 1 ELSE 0 END) AS active_cnt,
    SUM(CASE WHEN status = 0 THEN 1 ELSE 0 END) AS susp_cnt,
    SUM(CASE WHEN is_verify = 1 THEN 1 ELSE 0 END) AS pend_cnt,
    SUM(CASE WHEN is_verify = 2 THEN 1 ELSE 0 END) AS ver_cnt
  FROM tbl_user");
if ($sRes && ($sRow = $sRes->fetch_assoc())) {
    $stats['total'] = (int)$sRow['total'];
    $stats['active'] = (int)$sRow['active_cnt'];
    $stats['suspended'] = (int)$sRow['susp_cnt'];
    $stats['pending_verify'] = (int)$sRow['pend_cnt'];
    $stats['verified'] = (int)$sRow['ver_cnt'];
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
                  <h3><?php echo lc_h($lang['User_List_Management'] ?? 'User Management'); ?></h3>
                </div>
                <div class="col-sm-6 text-end">
                  <a href="selfie_verification.php?tab=pending" class="btn btn-warning btn-sm text-dark">
                    <i class="fa-solid fa-user-check me-1"></i> Selfie Queue (<?php echo $stats['pending_verify']; ?>)
                  </a>
                </div>
              </div>
            </div>
          </div>

          <div class="container-fluid general-widget">
            <!-- Quick Filter & Search Bar -->
            <div class="card mb-3">
              <div class="card-body py-3">
                <form method="GET" action="userlist.php" class="row g-2 align-items-center">
                  <div class="col-md-5">
                    <input type="text" name="q" class="form-control" value="<?php echo lc_h($q); ?>" placeholder="Search by ID, name, email, or phone...">
                  </div>
                  <div class="col-md-4">
                    <select name="filter" class="form-control">
                      <option value="all" <?php echo $filter === 'all' ? 'selected' : ''; ?>>All Users (<?php echo $stats['total']; ?>)</option>
                      <option value="active" <?php echo $filter === 'active' ? 'selected' : ''; ?>>Active (<?php echo $stats['active']; ?>)</option>
                      <option value="suspended" <?php echo $filter === 'suspended' ? 'selected' : ''; ?>>Suspended (<?php echo $stats['suspended']; ?>)</option>
                      <option value="subscribed" <?php echo $filter === 'subscribed' ? 'selected' : ''; ?>>Subscribed Premium</option>
                      <option value="pending_verify" <?php echo $filter === 'pending_verify' ? 'selected' : ''; ?>>Pending Selfie Review (<?php echo $stats['pending_verify']; ?>)</option>
                      <option value="verified" <?php echo $filter === 'verified' ? 'selected' : ''; ?>>Verified (<?php echo $stats['verified']; ?>)</option>
                    </select>
                  </div>
                  <div class="col-md-3 d-flex gap-2">
                    <button type="submit" class="btn btn-primary flex-grow-1"><i class="fa-solid fa-magnifying-glass me-1"></i> Filter</button>
                    <a href="userlist.php" class="btn btn-outline-secondary">Reset</a>
                  </div>
                </form>
              </div>
            </div>

            <div class="card">
              <div class="card-body">
                <div class="table-responsive">
                  <table class="table table-hover align-middle" id="basic-1">
                    <thead>
                      <tr>
                        <th>ID</th>
                        <th>User</th>
                        <th>Contact</th>
                        <th>Balance</th>
                        <th>Plan</th>
                        <th>Selfie / Verification</th>
                        <?php if ($canUpdate): ?><th>Account Status</th><?php endif; ?>
                        <th>Actions</th>
                      </tr>
                    </thead>
                    <tbody>
                      <?php foreach ($rows as $row):
                        $pic = trim((string)($row['profile_pic'] ?? ''));
                        if ($pic === '' && !empty($row['other_pic'])) {
                            $parts = explode('$;', (string)$row['other_pic']);
                            $pic = trim((string)($parts[0] ?? ''));
                        }
                        $selfie = trim((string)($row['identity_picture'] ?? ''));
                      ?>
                      <tr>
                        <td><strong>#<?php echo (int)$row['id']; ?></strong></td>
                        <td>
                          <div class="d-flex align-items-center gap-2">
                            <?php if ($pic !== ''): ?>
                              <img src="<?php echo lc_h($pic); ?>" alt="" class="rounded-circle" style="width:40px;height:40px;object-fit:cover;">
                            <?php endif; ?>
                            <div>
                              <div class="fw-bold">
                                <?php echo lc_h($row['name']); ?>
                                <?php if ((int)$row['is_verify'] === 2): ?>
                                  <i class="fa-solid fa-circle-check text-primary ms-1" title="Verified"></i>
                                <?php endif; ?>
                              </div>
                              <div class="small text-muted">Joined <?php echo lc_h(substr((string)$row['rdate'], 0, 10)); ?></div>
                            </div>
                          </div>
                        </td>
                        <td>
                          <div class="small"><?php echo lc_h($row['email']); ?></div>
                          <div class="small text-muted"><?php echo lc_h($row['ccode'] . $row['mobile']); ?></div>
                        </td>
                        <td>
                          <div class="small"><strong>Wallet:</strong> <?php echo number_format((float)$row['wallet'], 2) . ' ' . lc_h($set['currency'] ?? ''); ?></div>
                          <div class="small"><strong>Coins:</strong> <?php echo (float)$row['coin']; ?></div>
                        </td>
                        <td>
                          <?php if ((int)$row['is_subscribe'] === 1 && !empty($row['plan_title'])): ?>
                            <span class="badge bg-success"><?php echo lc_h($row['plan_title']); ?></span>
                            <?php if (!empty($row['plan_end_date'])): ?>
                              <div class="small text-muted">Ends <?php echo lc_h(substr((string)$row['plan_end_date'], 0, 10)); ?></div>
                            <?php endif; ?>
                          <?php else: ?>
                            <span class="badge bg-light text-dark border">Free</span>
                          <?php endif; ?>
                        </td>
                        <td>
                          <?php if ($selfie !== ''): ?>
                            <a href="<?php echo lc_h($selfie); ?>" target="_blank" rel="noopener">
                              <img src="<?php echo lc_h($selfie); ?>" alt="Selfie" class="rounded border me-1" style="width:44px;height:44px;object-fit:cover;">
                            </a>
                          <?php endif; ?>
                          <?php if ((int)$row['is_verify'] === 1): ?>
                            <?php if ($canUpdate): ?>
                              <span data-id="<?php echo (int)$row['id']; ?>" data-status="approve" data-type="selfie_verify" data-confirm="Approve verification for <?php echo lc_h($row['name']); ?>?" class="drop badge bg-success">Approve</span>
                              <span data-id="<?php echo (int)$row['id']; ?>" data-status="reject" data-type="selfie_verify" data-prompt-note="1" data-prompt-label="Rejection reason:" class="drop badge bg-danger">Reject</span>
                            <?php else: ?>
                              <span class="badge bg-warning text-dark">Pending</span>
                            <?php endif; ?>
                          <?php elseif ((int)$row['is_verify'] === 2): ?>
                            <span class="badge bg-primary">Verified</span>
                          <?php else: ?>
                            <span class="badge bg-secondary">Unverified</span>
                          <?php endif; ?>
                        </td>
                        <?php if ($canUpdate): ?>
                        <td>
                          <?php if ((int)$row['status'] === 1): ?>
                            <span data-id="<?php echo (int)$row['id']; ?>" data-status="0" data-type="update_status" coll-type="userstatus" data-confirm="Suspend user #<?php echo (int)$row['id']; ?> and revoke all active sessions?" class="drop badge bg-success" title="Click to suspend">Active (Suspend)</span>
                          <?php else: ?>
                            <span data-id="<?php echo (int)$row['id']; ?>" data-status="1" data-type="update_status" coll-type="userstatus" data-confirm="Reactivate user #<?php echo (int)$row['id']; ?>?" class="drop badge bg-danger" title="Click to activate">Suspended (Activate)</span>
                          <?php endif; ?>
                        </td>
                        <?php endif; ?>
                        <td class="text-nowrap">
                          <a href="user_info.php?user_id=<?php echo (int)$row['id']; ?>" class="btn btn-outline-primary btn-xs">Profile</a>
                          <?php if ($canWallet): ?>
                            <a href="wallet_manage.php?id=<?php echo (int)$row['id']; ?>" class="btn btn-outline-info btn-xs">Wallet</a>
                          <?php endif; ?>
                          <?php if ($canCoin): ?>
                            <a href="coin_manage.php?id=<?php echo (int)$row['id']; ?>" class="btn btn-outline-warning btn-xs">Coins</a>
                          <?php endif; ?>
                        </td>
                      </tr>
                      <?php endforeach; ?>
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
