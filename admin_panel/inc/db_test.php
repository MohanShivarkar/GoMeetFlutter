<?php

require_once 'Connection.php';

$result = $dating->query("SHOW TABLES");

if ($result) {
    echo "Database connected successfully!<br>";

    while ($row = $result->fetch_array()) {
        echo htmlspecialchars($row[0]) . "<br>";
    }
}