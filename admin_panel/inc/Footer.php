<?php 
require_once __DIR__ . '/Connection.php';
?>
<script src="assets/js/jquery-3.6.0.min.js"></script>
<script src="assets/js/bootstrap/bootstrap.bundle.min.js"></script>
<script src="assets/js/sidebar-menu.js"></script>
<script src="assets/js/script.js"></script>
<script>
$(document).ready(function() {
    $('.loader-wrapper').fadeOut('fast', function() {
        $(this).remove();
    });
});
</script>
