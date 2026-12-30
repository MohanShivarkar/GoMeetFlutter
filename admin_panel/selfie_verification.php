<?php
require 'inc/Header.php';
if (($_SESSION['stype'] ?? '') === 'Staff' && !in_array('Read', $ulist_per, true)) {
    http_response_code(401);
    require 'auth.php';
    exit();
}

$canUpdate = (($_SESSION['stype'] ?? '') === 'Admin') || in_array('Update', $ulist_per, true);
$tab = (string)($_GET['tab'] ?? 'pending');
if (!in_array($tab, array('pending', 'approved', 'unverified'), true)) {
    $tab = 'pending';
}

$counts = array('pending' => 0, 'approved' => 0, 'unverified' => 0);
$cRes = $dating->query("SELECT is_verify, COUNT(*) AS cnt FROM tbl_user GROUP BY is_verify");
if ($cRes) {
    while ($cRow = $cRes->fetch_assoc()) {
        $v = (int)$cRow['is_verify'];
        if ($v === 1) $counts['pending'] = (int)$cRow['cnt'];
        elseif ($v === 2) $counts['approved'] = (int)$cRow['cnt'];
        else $counts['unverified'] += (int)$cRow['cnt'];
    }
}

$targetVerify = ($tab === 'pending') ? 1 : (($tab === 'approved') ? 2 : 0);
$stmt = $dating->prepare("SELECT id, name, email, ccode, mobile, gender, rdate, status, profile_pic, other_pic, identity_picture, is_verify FROM tbl_user WHERE is_verify = ? ORDER BY id DESC LIMIT 200");
$stmt->bind_param('i', $targetVerify);
$stmt->execute();
$users = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
$stmt->close();

function lc_first_pic_path(array $u): string
{
    $raw = trim((string)($u['profile_pic'] ?? ''));
    if ($raw === '' && !empty($u['other_pic'])) {
        $parts = explode('$;', (string)$u['other_pic']);
        $raw = trim((string)($parts[0] ?? ''));
    }
    return $raw;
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
                  <h3>Selfie &amp; Identity Verification Queue</h3>
                  <p class="text-muted mb-0">Compare live sign-up selfies with profile photos before granting verified badges.</p>
                </div>
                <div class="col-sm-6 text-end">
                  <a href="userlist.php" class="btn btn-outline-primary btn-sm"><i class="fa-solid fa-users me-1"></i> All Users</a>
                </div>
              </div>
            </div>
          </div>

          <div class="container-fluid">
            <ul class="nav nav-pills mb-3">
              <li class="nav-item">
                <a class="nav-link <?php echo $tab === 'pending' ? 'active' : ''; ?>" href="selfie_verification.php?tab=pending">
                  Pending Review <span class="badge bg-warning text-dark ms-1"><?php echo $counts['pending']; ?></span>
                </a>
              </li>
              <li class="nav-item">
                <a class="nav-link <?php echo $tab === 'approved' ? 'active' : ''; ?>" href="selfie_verification.php?tab=approved">
                  Approved <span class="badge bg-success ms-1"><?php echo $counts['approved']; ?></span>
                </a>
              </li>
              <li class="nav-item">
                <a class="nav-link <?php echo $tab === 'unverified' ? 'active' : ''; ?>" href="selfie_verification.php?tab=unverified">
                  Unverified / Rejected <span class="badge bg-secondary ms-1"><?php echo $counts['unverified']; ?></span>
                </a>
              </li>
            </ul>

            <?php if (empty($users)): ?>
              <div class="card">
                <div class="card-body text-center py-5">
                  <i class="fa-solid fa-circle-check text-success fa-3x mb-3"></i>
                  <h5>No users in this verification queue</h5>
                  <p class="text-muted mb-0">All submitted selfies in this view have been reviewed.</p>
                </div>
              </div>
            <?php else: ?>
              <div class="row">
                <?php foreach ($users as $u):
                  $profilePic = lc_first_pic_path($u);
                  $selfiePic = trim((string)($u['identity_picture'] ?? ''));
                ?>
                  <div class="col-md-6 col-xl-4 mb-3">
                    <div class="card h-100 shadow-sm">
                      <div class="card-header py-2 d-flex justify-content-between align-items-center">
                        <div>
                          <strong>#<?php echo (int)$u['id']; ?> <?php echo lc_h($u['name']); ?></strong>
                          <div class="small text-muted"><?php echo lc_h($u['ccode'] . $u['mobile']); ?> &middot; <?php echo lc_h($u['gender']); ?></div>
                        </div>
                        <a href="user_info.php?user_id=<?php echo (int)$u['id']; ?>" class="btn btn-outline-secondary btn-xs">Details</a>
                      </div>
                      <div class="card-body">
                        <div class="row g-2 text-center">
                          <div class="col-6">
                            <div class="small text-muted mb-1">Profile Photo</div>
                            <?php if ($profilePic !== ''): ?>
                              <img src="<?php echo lc_h($profilePic); ?>" alt="Profile" class="img-fluid rounded border lc-zoom-img" style="height:170px;width:100%;object-fit:cover;cursor:pointer;">
                            <?php else: ?>
                              <div class="border rounded d-flex align-items-center justify-content-center bg-light text-muted" style="height:170px;">No Photo</div>
                            <?php endif; ?>
                          </div>
                          <div class="col-6">
                            <div class="small text-muted mb-1">Live Selfie / ID</div>
                            <?php if ($selfiePic !== ''): ?>
                              <img src="<?php echo lc_h($selfiePic); ?>" alt="Live Selfie" class="img-fluid rounded border lc-zoom-img" style="height:170px;width:100%;object-fit:cover;cursor:pointer;">
                            <?php else: ?>
                              <div class="border rounded d-flex align-items-center justify-content-center bg-light text-muted" style="height:170px;">Not Uploaded</div>
                            <?php endif; ?>
                          </div>
                        </div>
                        <div class="small text-muted mt-2">
                          Joined: <?php echo lc_h($u['rdate']); ?> &middot; Email: <?php echo lc_h($u['email']); ?>
                        </div>
                      </div>
                      <?php if ($canUpdate): ?>
                      <div class="card-footer d-flex gap-2 justify-content-between">
                        <?php if ((int)$u['is_verify'] !== 2): ?>
                          <button type="button"
                            class="btn btn-success btn-sm flex-grow-1 drop"
                            data-type="selfie_verify"
                            data-id="<?php echo (int)$u['id']; ?>"
                            data-status="approve"
                            data-confirm="Approve selfie verification for <?php echo lc_h($u['name']); ?>?">
                            <i class="fa-solid fa-check me-1"></i> Approve
                          </button>
                        <?php endif; ?>
                        <?php if ((int)$u['is_verify'] !== 0): ?>
                          <button type="button"
                            class="btn btn-danger btn-sm flex-grow-1 drop"
                            data-type="selfie_verify"
                            data-id="<?php echo (int)$u['id']; ?>"
                            data-status="reject"
                            data-prompt-note="1"
                            data-prompt-label="Reason for rejecting selfie (shown to user):">
                            <i class="fa-solid fa-xmark me-1"></i> Reject
                          </button>
                        <?php endif; ?>
                      </div>
                      <?php endif; ?>
                    </div>
                  </div>
                <?php endforeach; ?>
              </div>
            <?php endif; ?>
          </div>
        </div>
      </div>
    </div>

    <!-- Image Zoom Modal -->
    <div class="modal fade" id="lcImageZoomModal" tabindex="-1" aria-hidden="true">
      <div class="modal-dialog modal-dialog-centered modal-lg">
        <div class="modal-content bg-dark text-white">
          <div class="modal-header border-secondary py-2">
            <h6 class="modal-title">Photo Inspection</h6>
            <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Close"></button>
          </div>
          <div class="modal-body text-center p-2">
            <img id="lcZoomTarget" src="" alt="Zoom" class="img-fluid rounded" style="max-height:75vh;">
          </div>
        </div>
      </div>
    </div>

    <?php require 'inc/Footer.php'; ?>
    <script>
      $(document).on('click', '.lc-zoom-img', function() {
        $('#lcZoomTarget').attr('src', $(this).attr('src'));
        var modal = new bootstrap.Modal(document.getElementById('lcImageZoomModal'));
        modal.show();
      });
    </script>
  </body>
</html>
