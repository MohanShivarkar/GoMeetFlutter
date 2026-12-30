<?php
/**
 * Authenticated, CSRF-protected Admin Panel Action Entrypoint.
 *
 * Lives at admin root so `/inc/` remains strictly HTTP 403 Forbidden via .htaccess
 * while all admin forms and AJAX buttons submit safely through this endpoint.
 */
define('LC_ADMIN_ACTION_ROUTER', true);
require __DIR__ . '/inc/Operation.php';
