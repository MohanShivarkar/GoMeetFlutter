<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/UserSafety.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: public, max-age=300, stale-while-revalidate=600');

try {
    $rows = lc_rows(
        $dating,
        'SELECT id, question, answer, status FROM tbl_faq WHERE status = ? ORDER BY id ASC',
        'i',
        array(1)
    );
    $faqData = array();
    foreach ($rows as $row) {
        $faqData[] = array(
            'id' => (string)$row['id'],
            'question' => (string)($row['question'] ?? ''),
            'answer' => (string)($row['answer'] ?? ''),
            'status' => (string)($row['status'] ?? '1'),
        );
    }
    lc_json_response(200, true, 'Faq List Get Successfully!!', array(
        'FaqData' => $faqData,
    ));
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to load FAQs right now. Please try again.', array(
        'FaqData' => array(),
    ));
}
