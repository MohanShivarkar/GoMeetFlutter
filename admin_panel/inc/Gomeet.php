<?php
require_once __DIR__ . "/Connection.php";
require_once __DIR__ . "/AdminAuth.php";

if (!class_exists('Gomeet')) {
    class Gomeet
    {
        private $dating;

        public function __construct($dating)
        {
            $this->dating = $dating;
        }

        public function licensevalidate()
        {
            return 1;
        }

        /**
         * Hardened admin/staff login using prepared statements and bcrypt
         * password verification (auto-upgrading legacy plaintext records).
         */
        public function datinglogin($username, $password, $tblname)
        {
            $username = trim((string)$username);
            $password = (string)$password;
            if ($username === '' || $password === '') {
                return 0;
            }
            if ($tblname === 'admin') {
                $stmt = $this->dating->prepare('SELECT id, username, password FROM `admin` WHERE `username` = ? LIMIT 1');
                $stmt->bind_param('s', $username);
            } elseif ($tblname === 'tbl_manager') {
                $stmt = $this->dating->prepare('SELECT id, email, password, status FROM `tbl_manager` WHERE `email` = ? AND `status` = 1 LIMIT 1');
                $stmt->bind_param('s', $username);
            } else {
                return 0;
            }
            $stmt->execute();
            $row = $stmt->get_result()->fetch_assoc();
            $stmt->close();

            if (!$row) {
                return 0;
            }
            if (lc_admin_verify_password($this->dating, $password, (string)$row['password'], $tblname, (int)$row['id'])) {
                return 1;
            }
            return 0;
        }

        public function datinginsertdata($field_values, $data_values, $table)
        {
            return $this->datinginsertdata_Api($field_values, $data_values, $table) ? 1 : 0;
        }

        public function datingupdateData($field, $table, $where)
        {
            return $this->datingupdateData_Api($field, $table, $where) ? 1 : 0;
        }

        public function datingupdateData_single($field, $table, $where)
        {
            $q = "UPDATE `{$table}` SET {$field} {$where}";
            return $this->dating->query($q) ? 1 : 0;
        }

        public function datingDeleteData($where, $table)
        {
            return $this->datingDeleteData_Api($where, $table) ? 1 : 0;
        }

        public function datinginsertdata_Api($field_values, $data_values, $table)
        {
            $fields = implode(',', array_map(function ($f) {
                return '`' . preg_replace('/[^a-zA-Z0-9_]/', '', (string)$f) . '`';
            }, $field_values));
            $escaped = array_map(function ($v) {
                if ($v === null) {
                    return 'NULL';
                }
                return "'" . $this->dating->real_escape_string((string)$v) . "'";
            }, $data_values);
            $values = implode(',', $escaped);
            $q = "INSERT INTO `{$table}` ({$fields}) VALUES ({$values})";
            return $this->dating->query($q);
        }

        public function datinginsertdata_Api_Id($field_values, $data_values, $table)
        {
            $res = $this->datinginsertdata_Api($field_values, $data_values, $table);
            if ($res) {
                return $this->dating->insert_id;
            }
            return 0;
        }

        public function datingupdateData_Api($field, $table, $where)
        {
            $setParts = array();
            foreach ($field as $key => $value) {
                $col = preg_replace('/[^a-zA-Z0-9_]/', '', (string)$key);
                if ($value === null) {
                    $setParts[] = "`{$col}`=NULL";
                } else {
                    $setParts[] = "`{$col}`='" . $this->dating->real_escape_string((string)$value) . "'";
                }
            }
            $set = implode(',', $setParts);
            $q = "UPDATE `{$table}` SET {$set} {$where}";
            return $this->dating->query($q);
        }

        public function datingDeleteData_Api($where, $table)
        {
            $q = "DELETE FROM `{$table}` {$where}";
            return $this->dating->query($q);
        }
    }
}
?>
