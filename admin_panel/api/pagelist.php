<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/UserSafety.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: public, max-age=300, stale-while-revalidate=600');

try {
    $rows = lc_rows(
        $dating,
        'SELECT id, title, description FROM tbl_page WHERE status = ? ORDER BY id ASC',
        'i',
        array(1)
    );
    $pages = array();
    foreach ($rows as $row) {
        $pages[] = array(
            'title' => (string)($row['title'] ?? ''),
            'description' => (string)($row['description'] ?? ''),
        );
    }
    if (empty($pages)) {
        lc_json_response(200, false, 'Pages Not Founded!', array(
            'pagelist' => array(),
        ));
    }
    lc_json_response(200, true, 'Pages List Founded!', array(
        'pagelist' => $pages,
    ));
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to load legal pages right now. Please try again.', array(
        'pagelist' => array(),
    ));
}
