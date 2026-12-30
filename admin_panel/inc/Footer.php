<?php
require_once __DIR__ . '/Connection.php';
require_once __DIR__ . '/AdminAuth.php';
?>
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
    el.className = 'alert ' + (isSuccess ? 'alert-success' : 'alert-danger') + ' shadow-sm mb-2';
    el.style.borderRadius = '10px';
    el.innerHTML = '<strong>' + $('<div>').text(title || '').html() + '</strong>' +
      (message ? '<div class="small mt-1">' + $('<div>').text(message).html() + '</div>' : '');
    container.appendChild(el);
    setTimeout(function() {
      $(el).fadeOut(250, function() { $(this).remove(); });
    }, 3500);
  };

  $(document).ready(function() {
    $('.loader-wrapper').fadeOut('fast', function() {
      $(this).remove();
    });

    // Global CSRF-protected AJAX form handler for admin forms with hidden `type`
    $(document).on('submit', 'form[method="post"], form[method="POST"]', function(e) {
      var $form = $(this);
      if ($form.data('native-submit') == 1 || $form.find('input[name="type"]').length === 0) {
        return true;
      }
      e.preventDefault();
      var confirmMsg = $form.data('confirm');
      if (confirmMsg && !window.confirm(confirmMsg)) {
        return false;
      }
      var formData = new FormData(this);
      if (!formData.has('_csrf')) {
        formData.append('_csrf', getCsrfToken());
      }
      var $submitBtn = $form.find('button[type="submit"], button:not([type])').first();
      var origHtml = $submitBtn.html();
      $submitBtn.prop('disabled', true).text('Saving...');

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
            setTimeout(function() { window.location.href = res.action; }, 700);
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
      return false;
    });

    // Global CSRF-protected AJAX handler for `.drop` status/action badges
    $(document).on('click', '.drop', function(e) {
      e.preventDefault();
      var $el = $(this);
      var confirmMsg = $el.attr('data-confirm');
      if (confirmMsg && !window.confirm(confirmMsg)) {
        return false;
      }
      var payload = {
        _csrf: getCsrfToken(),
        id: $el.attr('data-id') || '',
        status: $el.attr('data-status') || '',
        type: $el.attr('data-type') || 'update_status',
        coll_type: $el.attr('coll-type') || '',
        page_name: window.location.pathname.split('/').pop() || 'dashboard.php',
        note: $el.attr('data-note') || ''
      };
      if ($el.attr('data-prompt-note') === '1') {
        var entered = window.prompt($el.attr('data-prompt-label') || 'Optional reason / note:');
        if (entered === null) return false;
        payload.note = entered;
      }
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
            }, 650);
          }
        },
        error: function(xhr) {
          var msg = 'Action failed.';
          try {
            var parsed = JSON.parse(xhr.responseText);
            if (parsed && parsed.message) msg = parsed.message;
          } catch (_) {}
          window.lcShowToast('Error', msg, false);
        }
      });
    });
  });
})(jQuery);
</script>
