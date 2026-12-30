<?php
require 'inc/Header.php';
require_once __DIR__ . '/inc/RazorpayHelper.php';

// Razorpay Live Switch & Secret Management is strictly Super-Admin only
lc_admin_require_auth(false, true);

$creds = lc_razorpay_credentials($dating);
$currentKeyId = (string)$creds['key_id'];
$currentMode = (strpos($currentKeyId, 'rzp_live_') === 0) ? 'live' : 'test';
$hasKeySecret = ($creds['key_secret'] !== '');
$hasWebhookSecret = ($creds['webhook_secret'] !== '');

$scheme = lc_admin_is_https() ? 'https' : 'http';
$host = (string)($_SERVER['HTTP_HOST'] ?? 'lovecloud24.com');
$webhookUrl = $scheme . '://' . $host . '/api/razorpay_webhook.php';

// Recent Razorpay audit logs
$auditRows = array();
try {
    $aRes = $dating->query("SELECT * FROM tbl_admin_audit_logs WHERE action IN ('razorpay_config_updated', 'razorpay_connection_tested') ORDER BY id DESC LIMIT 10");
    if ($aRes) {
        while ($r = $aRes->fetch_assoc()) {
            $auditRows[] = $r;
        }
    }
} catch (Throwable $ignore) {}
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
                  <h3>Razorpay Live / Test Switch</h3>
                  <p class="text-muted mb-0">Manage Razorpay checkout credentials, webhook signing secret, and switch safely between Test and Live modes.</p>
                </div>
                <div class="col-sm-6 text-end">
                  <?php if ($currentMode === 'live'): ?>
                    <span class="badge bg-success px-3 py-2 fs-6"><i class="fa-solid fa-circle-check me-1"></i> LIVE MODE ACTIVE</span>
                  <?php else: ?>
                    <span class="badge bg-warning text-dark px-3 py-2 fs-6"><i class="fa-solid fa-flask me-1"></i> TEST MODE ACTIVE</span>
                  <?php endif; ?>
                </div>
              </div>
            </div>
          </div>

          <div class="container-fluid">
            <!-- Status Cards -->
            <div class="row mb-3">
              <div class="col-md-4">
                <div class="card">
                  <div class="card-body">
                    <div class="text-muted small">Active Key ID</div>
                    <h6 class="mt-1 mb-0 font-monospace"><?php echo $currentKeyId !== '' ? lc_h($currentKeyId) : 'Not configured'; ?></h6>
                  </div>
                </div>
              </div>
              <div class="col-md-4">
                <div class="card">
                  <div class="card-body">
                    <div class="text-muted small">Key Secret (Server-Only)</div>
                    <h6 class="mt-1 mb-0">
                      <?php if ($hasKeySecret): ?>
                        <span class="text-success"><i class="fa-solid fa-lock me-1"></i> Configured (masked)</span>
                      <?php else: ?>
                        <span class="text-danger"><i class="fa-solid fa-triangle-exclamation me-1"></i> Missing</span>
                      <?php endif; ?>
                    </h6>
                  </div>
                </div>
              </div>
              <div class="col-md-4">
                <div class="card">
                  <div class="card-body">
                    <div class="text-muted small">Webhook Signing Secret</div>
                    <h6 class="mt-1 mb-0">
                      <?php if ($hasWebhookSecret): ?>
                        <span class="text-success"><i class="fa-solid fa-shield-halved me-1"></i> Configured (masked)</span>
                      <?php else: ?>
                        <span class="text-danger"><i class="fa-solid fa-triangle-exclamation me-1"></i> Missing (webhooks return 503)</span>
                      <?php endif; ?>
                    </h6>
                  </div>
                </div>
              </div>
            </div>

            <div class="row">
              <div class="col-lg-7">
                <div class="card">
                  <div class="card-header">
                    <h5 class="mb-0">Configure Razorpay Environment &amp; Keys</h5>
                  </div>
                  <div class="card-body">
                    <form method="POST" id="razorpayConfigForm" data-confirm="Apply these Razorpay settings now? Make sure Key ID, Key Secret, and Webhook Secret match the selected mode.">
                      <input type="hidden" name="type" value="razorpay_config"/>
                      <input type="hidden" name="_csrf" value="<?php echo lc_h($__lcCsrfToken); ?>"/>

                      <div class="mb-3">
                        <label class="form-label fw-bold">Target Mode</label>
                        <select name="rzp_mode" id="rzpModeSelect" class="form-control" required>
                          <option value="test" <?php echo $currentMode === 'test' ? 'selected' : ''; ?>>Test Mode (rzp_test_...)</option>
                          <option value="live" <?php echo $currentMode === 'live' ? 'selected' : ''; ?>>Live Mode — Real Payments (rzp_live_...)</option>
                        </select>
                        <div class="form-text">Switching to Live Mode enforces a valid <code>rzp_live_</code> Key ID, a Key Secret, and a Webhook Secret.</div>
                      </div>

                      <div class="mb-3">
                        <label class="form-label fw-bold">Razorpay Key ID <span class="text-danger">*</span></label>
                        <input type="text" class="form-control font-monospace" name="rzp_key_id" value="<?php echo lc_h($currentKeyId); ?>" placeholder="rzp_live_xxxxxxxxxxxxxx" required>
                      </div>

                      <div class="mb-3">
                        <label class="form-label fw-bold">Razorpay Key Secret</label>
                        <input type="password" class="form-control font-monospace" name="rzp_key_secret" value="" placeholder="<?php echo $hasKeySecret ? 'Leave blank to keep existing stored secret' : 'Enter Razorpay Key Secret'; ?>" autocomplete="new-password">
                        <div class="form-text">Stored strictly server-side in <code>tbl_setting.razorpay_key_secret</code>. Never returned to public APIs or browser clients.</div>
                      </div>

                      <div class="mb-3">
                        <label class="form-label fw-bold">Razorpay Webhook Secret</label>
                        <input type="password" class="form-control font-monospace" name="rzp_webhook_secret" value="" placeholder="<?php echo $hasWebhookSecret ? 'Leave blank to keep existing webhook secret' : 'Enter secret from Razorpay Dashboard -> Webhooks'; ?>" autocomplete="new-password">
                      </div>

                      <div class="mb-3 form-check">
                        <input type="checkbox" class="form-check-input" id="rzpPublish" name="rzp_publish" value="1" checked>
                        <label class="form-check-label" for="rzpPublish">Enable Razorpay on Premium Plans, Coin Packages &amp; Wallet Top-Up</label>
                      </div>

                      <div class="d-flex gap-2 flex-wrap">
                        <button type="submit" class="btn btn-primary"><i class="fa-solid fa-floppy-disk me-1"></i> Save Razorpay Configuration</button>
                        <button type="button" class="btn btn-outline-info" id="btnTestRazorpay"><i class="fa-solid fa-plug-circle-check me-1"></i> Test Live/Test API Credentials</button>
                      </div>
                      <div id="rzpTestResult" class="mt-3"></div>
                    </form>
                  </div>
                </div>
              </div>

              <div class="col-lg-5">
                <div class="card">
                  <div class="card-header">
                    <h5 class="mb-0">Webhook Setup Checklist</h5>
                  </div>
                  <div class="card-body">
                    <p class="small text-muted">Configure this exact endpoint in <strong>Razorpay Dashboard &rarr; Settings &rarr; Webhooks</strong>:</p>
                    <div class="input-group mb-3">
                      <input type="text" class="form-control font-monospace small" id="webhookUrlInput" value="<?php echo lc_h($webhookUrl); ?>" readonly>
                      <button class="btn btn-outline-secondary" type="button" onclick="navigator.clipboard.writeText(document.getElementById('webhookUrlInput').value); window.lcShowToast('Copied', 'Webhook URL copied to clipboard.', true);">Copy</button>
                    </div>
                    <ul class="small mb-0 ps-3">
                      <li>Subscribe to events: <code>payment.captured</code> and <code>order.paid</code>.</li>
                      <li>Copy the Webhook Secret you choose in Razorpay into the field on the left.</li>
                      <li>Click <strong>Test Live/Test API Credentials</strong> to confirm Razorpay accepts your Key ID + Secret before going live (read-only check; zero charges).</li>
                      <li>After switching to Live Mode, verify one small &#8377;1 test transaction and refund.</li>
                    </ul>
                  </div>
                </div>

                <div class="card">
                  <div class="card-header">
                    <h5 class="mb-0">Recent Razorpay Admin Audit Log</h5>
                  </div>
                  <div class="card-body p-0">
                    <?php if (empty($auditRows)): ?>
                      <p class="text-muted small p-3 mb-0">No Razorpay changes recorded yet.</p>
                    <?php else: ?>
                      <div class="table-responsive">
                        <table class="table table-sm mb-0">
                          <thead><tr><th>Time</th><th>Admin</th><th>Action</th></tr></thead>
                          <tbody>
                            <?php foreach ($auditRows as $a): ?>
                              <tr>
                                <td class="small text-nowrap"><?php echo lc_h($a['created_at']); ?></td>
                                <td class="small"><?php echo lc_h($a['admin_user']); ?></td>
                                <td class="small"><code><?php echo lc_h($a['action']); ?></code></td>
                              </tr>
                            <?php endforeach; ?>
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
    <script>
      $('#btnTestRazorpay').on('click', function() {
        var $btn = $(this);
        var $out = $('#rzpTestResult');
        $btn.prop('disabled', true).text('Testing...');
        $out.html('');
        $.ajax({
          url: 'admin_action.php',
          type: 'POST',
          data: {
            _csrf: $('meta[name="csrf-token"]').attr('content'),
            type: 'razorpay_test_connection'
          },
          dataType: 'json',
          success: function(res) {
            var ok = res && res.Result === 'true';
            $out.html('<div class="alert ' + (ok ? 'alert-success' : 'alert-danger') + ' py-2 mb-0">' +
              '<strong>' + $('<div>').text(res.title || '').html() + '</strong>: ' +
              $('<div>').text(res.message || '').html() + '</div>');
          },
          error: function() {
            $out.html('<div class="alert alert-danger py-2 mb-0">Unable to reach Razorpay test endpoint.</div>');
          },
          complete: function() {
            $btn.prop('disabled', false).html('<i class="fa-solid fa-plug-circle-check me-1"></i> Test Live/Test API Credentials');
          }
        });
      });
    </script>
  </body>
</html>
