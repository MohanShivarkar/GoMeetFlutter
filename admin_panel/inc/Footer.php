<?php
require_once __DIR__ . '/Connection.php';
require_once __DIR__ . '/AdminAuth.php';
?>
<!-- Styled LoveCloud Admin Confirmation & Input Modal (replaces native browser confirm/prompt) -->
<div class="modal fade" id="lcActionModal" tabindex="-1" aria-hidden="true" data-bs-backdrop="static">
  <div class="modal-dialog modal-dialog-centered" style="max-width: 440px;">
    <div class="modal-content border-0 shadow-lg" style="border-radius: 16px; overflow: hidden;">
      <div class="modal-body p-4 text-center">
        <div id="lcModalIconWrap" class="mx-auto mb-3 d-flex align-items-center justify-content-center"
             style="width: 56px; height: 56px; border-radius: 50%; background: rgba(255, 75, 110, 0.12); color: #ff4b6e; font-size: 24px;">
          <i id="lcModalIcon" class="fa-solid fa-circle-question"></i>
        </div>
        <h5 id="lcModalTitle" class="fw-bold mb-2">Confirm Action</h5>
        <p id="lcModalMessage" class="text-muted mb-0" style="font-size: 14px; line-height: 1.5;"></p>
        <div id="lcModalNoteWrap" class="text-start mt-3" style="display: none;">
          <label id="lcModalNoteLabel" for="lcModalNoteInput" class="form-label small fw-semibold mb-1">Reason / Note</label>
          <textarea id="lcModalNoteInput" class="form-control" rows="3" placeholder="Enter reason or note (optional)..." style="border-radius: 10px; font-size: 13.5px;"></textarea>
        </div>
      </div>
      <div class="modal-footer border-0 px-4 pb-4 pt-0 d-flex gap-2 justify-content-center">
        <button type="button" class="btn btn-light flex-grow-1 py-2 fw-semibold" data-bs-dismiss="modal" style="border-radius: 10px;">Cancel</button>
        <button type="button" id="lcModalConfirmBtn" class="btn btn-primary flex-grow-1 py-2 fw-semibold" style="border-radius: 10px;">Confirm</button>
      </div>
    </div>
  </div>
</div>

<style>
  .modal-backdrop.show { backdrop-filter: blur(3px); }
  body.dark-only #lcActionModal .modal-content { background: #1e1d2b; color: #f3f4f6; }
  body.dark-only #lcActionModal .text-muted { color: #a1a1b5 !important; }
  body.dark-only #lcActionModal .form-control { background: #14131d; border-color: rgba(255,255,255,0.14); color: #fff; }
  body.dark-only #lcActionModal .btn-light { background: rgba(255,255,255,0.08); border-color: transparent; color: #e5e7eb; }
</style>

<script src="assets/js/jquery-3.6.0.min.js"></script>
<script src="assets/js/bootstrap/bootstrap.bundle.min.js"></script>
<script src="assets/js/sidebar-menu.js"></script>
<script src="assets/js/script.js"></script>
<script>
(function($) {
  'use strict';

  function getCsrfToken() {
    var meta = document.querySelector('meta[name="csrf-token"]');
    return meta ? meta.getAttribute('content') : '';
  }

  window.lcShowToast = function(title, message, isSuccess) {
    var container = document.getElementById('lcToastContainer');
    if (!container) return;
    var el = document.createElement('div');
    el.className = 'alert ' + (isSuccess ? 'alert-success' : 'alert-danger') + ' shadow mb-2 d-flex align-items-start gap-2 border-0';
    el.style.borderRadius = '12px';
    el.style.padding = '12px 14px';
    el.innerHTML =
      '<i class="fa-solid ' + (isSuccess ? 'fa-circle-check' : 'fa-circle-exclamation') + ' mt-1"></i>' +
      '<div><strong>' + $('<div>').text(title || '').html() + '</strong>' +
      (message ? '<div class="small mt-1">' + $('<div>').text(message).html() + '</div>' : '') + '</div>';
    container.appendChild(el);
    setTimeout(function() {
      $(el).fadeOut(250, function() { $(this).remove(); });
    }, 3600);
  };

  /**
   * Premium Bootstrap modal replacing native window.confirm() and window.prompt().
   * opts: { title, message, confirmLabel, tone ('success'|'danger'|'warning'|'primary'), showNote, noteLabel, onConfirm(noteValue) }
   */
  window.lcOpenActionModal = function(opts) {
    var modalEl = document.getElementById('lcActionModal');
    if (!modalEl || typeof bootstrap === 'undefined') {
      if (opts.onConfirm) opts.onConfirm('');
      return;
    }

    var tone = opts.tone || 'primary';
    var palettes = {
      success: { bg: 'rgba(25, 135, 84, 0.14)', color: '#198754', icon: 'fa-circle-check', btn: 'btn-success' },
      danger:  { bg: 'rgba(220, 53, 69, 0.14)', color: '#dc3545', icon: 'fa-triangle-exclamation', btn: 'btn-danger' },
      warning: { bg: 'rgba(255, 193, 7, 0.18)', color: '#d97706', icon: 'fa-shield-halved', btn: 'btn-warning text-dark' },
      primary: { bg: 'rgba(255, 75, 110, 0.14)', color: '#ff4b6e', icon: 'fa-circle-question', btn: 'btn-primary' }
    };
    var pal = palettes[tone] || palettes.primary;

    $('#lcModalIconWrap').css({ background: pal.bg, color: pal.color });
    $('#lcModalIcon').attr('class', 'fa-solid ' + pal.icon);
    $('#lcModalTitle').text(opts.title || 'Confirm Action');
    $('#lcModalMessage').text(opts.message || 'Are you sure you want to proceed?');

    var $noteWrap = $('#lcModalNoteWrap');
    var $noteInput = $('#lcModalNoteInput');
    $noteInput.val('');
    if (opts.showNote) {
      $('#lcModalNoteLabel').text(opts.noteLabel || 'Reason / Note (optional)');
      $noteWrap.show();
    } else {
      $noteWrap.hide();
    }

    var $confirmBtn = $('#lcModalConfirmBtn');
    $confirmBtn
      .attr('class', 'btn flex-grow-1 py-2 fw-semibold ' + pal.btn)
      .prop('disabled', false)
      .text(opts.confirmLabel || 'Confirm')
      .off('click')
      .on('click', function() {
        var noteVal = opts.showNote ? ($noteInput.val() || '').trim() : '';
        $confirmBtn.prop('disabled', true).html('<span class="spinner-border spinner-border-sm me-1"></span> Processing...');
        var instance = bootstrap.Modal.getInstance(modalEl);
        if (instance) instance.hide();
        if (opts.onConfirm) opts.onConfirm(noteVal);
      });

    var modal = bootstrap.Modal.getOrCreateInstance(modalEl);
    modal.show();
    if (opts.showNote) {
      setTimeout(function() { $noteInput.trigger('focus'); }, 220);
    }
  };

  function submitAdminForm($form, formEl) {
    var formData = new FormData(formEl);
    if (!formData.has('_csrf')) {
      formData.append('_csrf', getCsrfToken());
    }
    var $submitBtn = $form.find('button[type="submit"], button:not([type])').first();
    var origHtml = $submitBtn.html();
    $submitBtn.prop('disabled', true).html('<span class="spinner-border spinner-border-sm me-1"></span> Saving...');

    $.ajax({
      url: 'admin_action.php',
      type: 'POST',
      data: formData,
      processData: false,
      contentType: false,
      headers: { 'X-CSRF-Token': getCsrfToken() },
      dataType: 'json',
      success: function(res) {
        var ok = res && (res.Result === 'true' || res.Result === true);
        window.lcShowToast(res.title || (ok ? 'Success' : 'Error'), res.message || '', ok);
        if (ok && res.action) {
          setTimeout(function() { window.location.href = res.action; }, 650);
        } else {
          $submitBtn.prop('disabled', false).html(origHtml);
        }
      },
      error: function(xhr) {
        var msg = 'Request failed. Please check your session and try again.';
        try {
          var parsed = JSON.parse(xhr.responseText);
          if (parsed && parsed.message) msg = parsed.message;
        } catch (_) {}
        window.lcShowToast('Error', msg, false);
        $submitBtn.prop('disabled', false).html(origHtml);
      }
    });
  }

  function executeDropAction(payload, $el) {
    var origHtml = $el.html();
    $el.css('pointer-events', 'none').addClass('opacity-75');
    $.ajax({
      url: 'admin_action.php',
      type: 'POST',
      data: payload,
      headers: { 'X-CSRF-Token': getCsrfToken() },
      dataType: 'json',
      success: function(res) {
        var ok = res && (res.Result === 'true' || res.Result === true);
        window.lcShowToast(res.title || (ok ? 'Updated' : 'Error'), res.message || '', ok);
        if (ok) {
          setTimeout(function() {
            if (res.action && res.action !== 'reload') {
              window.location.href = res.action;
            } else {
              window.location.reload();
            }
          }, 600);
        } else {
          $el.css('pointer-events', '').removeClass('opacity-75').html(origHtml);
        }
      },
      error: function(xhr) {
        var msg = 'Action failed.';
        try {
          var parsed = JSON.parse(xhr.responseText);
          if (parsed && parsed.message) msg = parsed.message;
        } catch (_) {}
        window.lcShowToast('Error', msg, false);
        $el.css('pointer-events', '').removeClass('opacity-75').html(origHtml);
      }
    });
  }

  $(document).ready(function() {
    $('.loader-wrapper').fadeOut('fast', function() {
      $(this).remove();
    });

    // Global CSRF-protected AJAX form handler with styled confirmation modal
    $(document).on('submit', 'form[method="post"], form[method="POST"]', function(e) {
      var formEl = this;
      var $form = $(this);
      if ($form.data('native-submit') == 1 || $form.find('input[name="type"]').length === 0) {
        return true;
      }
      e.preventDefault();
      var confirmMsg = $form.attr('data-confirm');
      if (confirmMsg) {
        window.lcOpenActionModal({
          title: $form.attr('data-confirm-title') || 'Confirm Changes',
          message: confirmMsg,
          confirmLabel: 'Yes, Save',
          tone: 'primary',
          onConfirm: function() {
            submitAdminForm($form, formEl);
          }
        });
        return false;
      }
      submitAdminForm($form, formEl);
      return false;
    });

    // Global CSRF-protected AJAX handler for `.drop` action buttons & badges
    $(document).on('click', '.drop', function(e) {
      e.preventDefault();
      var $el = $(this);
      var payload = {
        _csrf: getCsrfToken(),
        id: $el.attr('data-id') || '',
        status: $el.attr('data-status') || '',
        type: $el.attr('data-type') || 'update_status',
        coll_type: $el.attr('coll-type') || '',
        page_name: window.location.pathname.split('/').pop() || 'dashboard.php',
        note: $el.attr('data-note') || ''
      };

      var confirmMsg = $el.attr('data-confirm') || '';
      var promptNote = $el.attr('data-prompt-note') === '1';
      var promptLabel = $el.attr('data-prompt-label') || 'Reason / Note (optional)';

      if (!confirmMsg && !promptNote) {
        executeDropAction(payload, $el);
        return false;
      }

      var actionStatus = (payload.status || '').toLowerCase();
      var isDanger = actionStatus === 'reject' || actionStatus === 'suspend_user' || actionStatus === '0' || payload.type === 'reject_payout';
      var isSuccess = actionStatus === 'approve' || actionStatus === 'resolve' || (payload.coll_type === 'userstatus' && actionStatus === '1');
      var tone = isDanger ? 'danger' : (isSuccess ? 'success' : 'primary');

      var modalTitle = $el.attr('data-modal-title') ||
        (actionStatus === 'approve' ? 'Approve Verification' :
         actionStatus === 'reject' ? 'Reject Verification' :
         actionStatus === 'suspend_user' ? 'Suspend User Account' :
         payload.type === 'reject_payout' ? 'Reject Payout & Refund Coins' :
         actionStatus === 'resolve' ? 'Resolve Report' :
         actionStatus === 'dismiss' ? 'Dismiss Report' : 'Confirm Action');

      var confirmLabel = $el.attr('data-confirm-label') ||
        (actionStatus === 'approve' ? 'Approve' :
         actionStatus === 'reject' ? 'Reject' :
         actionStatus === 'suspend_user' ? 'Suspend User' :
         payload.type === 'reject_payout' ? 'Reject & Refund' :
         actionStatus === 'resolve' ? 'Mark Resolved' :
         actionStatus === 'dismiss' ? 'Dismiss' : 'Confirm');

      window.lcOpenActionModal({
        title: modalTitle,
        message: confirmMsg || promptLabel,
        confirmLabel: confirmLabel,
        tone: tone,
        showNote: promptNote,
        noteLabel: promptLabel,
        onConfirm: function(noteVal) {
          if (promptNote) {
            payload.note = noteVal;
          }
          executeDropAction(payload, $el);
        }
      });
      return false;
    });
  });
})(jQuery);
</script>
