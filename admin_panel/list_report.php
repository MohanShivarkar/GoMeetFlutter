<?php
require 'inc/Header.php';
if (($_SESSION['stype'] ?? '') === 'Staff' && !in_array('Read', $report_per, true)) {
    http_response_code(401);
    require 'auth.php';
    exit();
}

$canUpdate = (($_SESSION['stype'] ?? '') === 'Admin') || in_array('Update', $report_per, true);
$tab = (string)($_GET['tab'] ?? 'pending');
if (!in_array($tab, array('pending', 'resolved', 'dismissed', 'all'), true)) {
    $tab = 'pending';
}

$counts = array('pending' => 0, 'resolved' => 0, 'dismissed' => 0, 'all' => 0);
$cRes = $dating->query("SELECT COALESCE(status, 'pending') AS st, COUNT(*) AS cnt FROM report GROUP BY COALESCE(status, 'pending')");
if ($cRes) {
    while ($cRow = $cRes->fetch_assoc()) {
        $st = (string)$cRow['st'];
        $cnt = (int)$cRow['cnt'];
        $counts['all'] += $cnt;
        if (isset($counts[$st])) {
            $counts[$st] = $cnt;
        }
    }
}

$where = $tab === 'all' ? '1=1' : "COALESCE(r.status, 'pending') = ?";
// Per UserSafety.php: `r.uid` is the reporter, `r.reporter_id` is the reported profile.
$sql = "SELECT r.*,
               reporter.name AS reporter_name, reporter.mobile AS reporter_mobile,
               reported.name AS reported_name, reported.mobile AS reported_mobile, reported.status AS reported_status
        FROM report r
        LEFT JOIN tbl_user reporter ON reporter.id = r.uid
        LEFT JOIN tbl_user reported ON reported.id = r.reporter_id
        WHERE {$where}
        ORDER BY r.id DESC
        LIMIT 250";
$stmt = $dating->prepare($sql);
if ($tab !== 'all') {
    $stmt->bind_param('s', $tab);
}
$stmt->execute();
$reports = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
$stmt->close();
?>
    <div class="page-wrapper compact-wrapper" id="pageWrapper">
      <?php require 'inc/Navbar.php'; ?>
      <div class="page-body-wrapper">
        <?php require 'inc/Sidebar.php'; ?>
        <div class="page-body">
          <div class="container-fluid">
            <div class="page-title">
              <div class="row">
                <div class="col-sm-6">
                  <h3>User Safety &amp; Report Moderation</h3>
                  <p class="text-muted mb-0">Review abuse reports, suspend offending accounts, or dismiss resolved reports.</p>
                </div>
              </div>
            </div>
          </div>

          <div class="container-fluid">
            <ul class="nav nav-pills mb-3">
              <li class="nav-item">
                <a class="nav-link <?php echo $tab === 'pending' ? 'active' : ''; ?>" href="list_report.php?tab=pending">
                  Pending <span class="badge bg-danger ms-1"><?php echo $counts['pending']; ?></span>
                </a>
              </li>
              <li class="nav-item">
                <a class="nav-link <?php echo $tab === 'resolved' ? 'active' : ''; ?>" href="list_report.php?tab=resolved">
                  Resolved <span class="badge bg-success ms-1"><?php echo $counts['resolved']; ?></span>
                </a>
              </li>
              <li class="nav-item">
                <a class="nav-link <?php echo $tab === 'dismissed' ? 'active' : ''; ?>" href="list_report.php?tab=dismissed">
                  Dismissed <span class="badge bg-secondary ms-1"><?php echo $counts['dismissed']; ?></span>
                </a>
              </li>
              <li class="nav-item">
                <a class="nav-link <?php echo $tab === 'all' ? 'active' : ''; ?>" href="list_report.php?tab=all">
                  All <span class="badge bg-light text-dark ms-1"><?php echo $counts['all']; ?></span>
                </a>
              </li>
            </ul>

            <div class="card">
              <div class="card-body">
                <div class="table-responsive">
                  <table class="table table-hover align-middle" id="basic-1">
                    <thead>
                      <tr>
                        <th>#</th>
                        <th>Reporter</th>
                        <th>Reported User</th>
                        <th>Reason / Comment</th>
                        <th>Date</th>
                        <th>Status</th>
                        <?php if ($canUpdate): ?><th>Moderation Actions</th><?php endif; ?>
                      </tr>
                    </thead>
                    <tbody>
                      <?php if (empty($reports)): ?>
                        <tr><td colspan="7" class="text-center text-muted py-4">No reports in this queue.</td></tr>
                      <?php else: ?>
                        <?php foreach ($reports as $row):
                          $st = (string)($row['status'] ?? 'pending');
                          $reportedUid = (int)$row['reporter_id'];
                          $reporterUid = (int)$row['uid'];
                        ?>
                        <tr>
                          <td>#<?php echo (int)$row['id']; ?></td>
                          <td>
                            <a href="user_info.php?user_id=<?php echo $reporterUid; ?>"><?php echo lc_h($row['reporter_name'] ?? ('User #' . $reporterUid)); ?></a>
                            <div class="small text-muted">ID #<?php echo $reporterUid; ?></div>
                          </td>
                          <td>
                            <a href="user_info.php?user_id=<?php echo $reportedUid; ?>" class="fw-bold text-danger">
                              <?php echo lc_h($row['reported_name'] ?? ('User #' . $reportedUid)); ?>
                            </a>
                            <div class="small text-muted">
                              ID #<?php echo $reportedUid; ?> &middot;
                              <?php echo ((int)($row['reported_status'] ?? 1) === 1) ? '<span class="text-success">Active</span>' : '<span class="text-danger">Suspended</span>'; ?>
                            </div>
                          </td>
                          <td style="max-width:260px;">
                            <div><?php echo lc_h($row['comment']); ?></div>
                            <?php if (!empty($row['admin_note'])): ?>
                              <div class="small text-muted mt-1"><em>Note: <?php echo lc_h($row['admin_note']); ?></em></div>
                            <?php endif; ?>
                          </td>
                          <td class="text-nowrap small"><?php echo lc_h($row['report_date']); ?></td>
                          <td>
                            <?php if ($st === 'resolved'): ?>
                              <span class="badge bg-success">Resolved</span>
                            <?php elseif ($st === 'dismissed'): ?>
                              <span class="badge bg-secondary">Dismissed</span>
                            <?php else: ?>
                              <span class="badge bg-warning text-dark">Pending</span>
                            <?php endif; ?>
                          </td>
                          <?php if ($canUpdate): ?>
                          <td class="text-nowrap">
                            <?php if ($st === 'pending'): ?>
                              <button type="button" class="btn btn-danger btn-xs drop"
                                data-type="report_action"
                                data-id="<?php echo (int)$row['id']; ?>"
                                data-status="suspend_user"
                                data-confirm="Suspend reported user #<?php echo $reportedUid; ?>, revoke their sessions, and mark report resolved?">
                                Suspend User
                              </button>
                              <button type="button" class="btn btn-success btn-xs drop"
                                data-type="report_action"
                                data-id="<?php echo (int)$row['id']; ?>"
                                data-status="resolve"
                                data-prompt-note="1"
                                data-prompt-label="Resolution note (optional):">
                                Resolve
                              </button>
                              <button type="button" class="btn btn-outline-secondary btn-xs drop"
                                data-type="report_action"
                                data-id="<?php echo (int)$row['id']; ?>"
                                data-status="dismiss"
                                data-prompt-note="1"
                                data-prompt-label="Dismissal note (optional):">
                                Dismiss
                              </button>
                            <?php else: ?>
                              <span class="small text-muted"><?php echo lc_h($row['resolved_at'] ?? 'Closed'); ?></span>
                            <?php endif; ?>
                          </td>
                          <?php endif; ?>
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
