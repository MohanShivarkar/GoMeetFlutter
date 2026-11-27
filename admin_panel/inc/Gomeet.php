<?php
require_once __DIR__ . "/Connection.php";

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

        public function datinglogin($username, $password, $tblname)
        {
            $licenseResult = $this->licensevalidate();
            if ($licenseResult == 1) {
                if ($tblname == 'admin') {
                    $q = "SELECT * FROM " . $tblname . " WHERE username='" . $username . "' AND password='" . $password . "'";
                    return $this->dating->query($q)->num_rows;
                } else {
                    $q = "SELECT * FROM " . $tblname . " WHERE email='" . $username . "' AND password='" . $password . "'";
                    return $this->dating->query($q)->num_rows;
                }
            } else {
                return -1;
            }
        }

        public function datinginsertdata_Api($field_values, $data_values, $table) {
            $fields = implode(',', $field_values);
            $escaped = array_map(function($v) { return $this->dating->real_escape_string($v); }, $data_values);
            $values = "'" . implode("','", $escaped) . "'";
            $q = "INSERT INTO $table ($fields) VALUES ($values)";
            return $this->dating->query($q);
        }

        public function datinginsertdata_Api_Id($field_values, $data_values, $table) {
            $fields = implode(',', $field_values);
            $escaped = array_map(function($v) { return $this->dating->real_escape_string($v); }, $data_values);
            $values = "'" . implode("','", $escaped) . "'";
            $q = "INSERT INTO $table ($fields) VALUES ($values)";
            $res = $this->dating->query($q);
            if ($res) {
                return $this->dating->insert_id;
            }
            return 0;
        }

        public function datingupdateData_Api($field, $table, $where) {
            $setParts = array();
            foreach ($field as $key => $value) {
                $setParts[] = "$key='" . $this->dating->real_escape_string($value) . "'";
            }
            $set = implode(',', $setParts);
            $q = "UPDATE $table SET $set $where";
            return $this->dating->query($q);
        }

        public function datingDeleteData_Api($where, $table) {
            $q = "DELETE FROM $table $where";
            return $this->dating->query($q);
        }
    }
}
?>
