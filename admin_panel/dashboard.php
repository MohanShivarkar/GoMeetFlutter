<?php 
require 'inc/Header.php';
require_once __DIR__ . '/inc/RazorpayHelper.php';
lc_razorpay_ensure_table($dating);
$__rzpCreds = lc_razorpay_credentials($dating);
$__dashRev = (float)(($dating->query("SELECT COALESCE(SUM(amount_display),0) AS tot FROM tbl_razorpay_orders WHERE status='paid'")->fetch_assoc()['tot']) ?? 0);
$__dashPendingSelfies = (int)(($dating->query("SELECT COUNT(*) AS cnt FROM tbl_user WHERE is_verify = 1")->fetch_assoc()['cnt']) ?? 0);
$__dashPendingReports = (int)(($dating->query("SELECT COUNT(*) AS cnt FROM report WHERE COALESCE(status,'pending') = 'pending'")->fetch_assoc()['cnt']) ?? 0);
$__dashPendingPayouts = (int)(($dating->query("SELECT COUNT(*) AS cnt FROM payout_setting WHERE LOWER(status) = 'pending'")->fetch_assoc()['cnt']) ?? 0);
?>
    <!-- Loader ends-->
    <!-- page-wrapper Start-->
    <div class="page-wrapper compact-wrapper" id="pageWrapper">
      <!-- Page Header Start-->
    <?php require 'inc/Navbar.php';?>
      <!-- Page Header Ends-->
      <!-- Page Body Start-->
      <div class="page-body-wrapper">
        <!-- Page Sidebar Start-->
       <?php require 'inc/Sidebar.php';?>
        <!-- Page Sidebar Ends-->
        <div class="page-body">
          <div class="container-fluid">
            <div class="page-title">
              <div class="row align-items-center">
                <div class="col-sm-6">
                  <h3>LoveCloud Command Center</h3>
                </div>
                <div class="col-sm-6 text-end">
                  <?php if (($_SESSION['stype'] ?? '') === 'Admin'): ?>
                    <a href="razorpay_settings.php" class="badge <?php echo $__rzpCreds['mode'] === 'live' ? 'bg-success' : 'bg-warning text-dark'; ?> px-3 py-2 text-decoration-none">
                      Razorpay: <?php echo strtoupper(lc_h($__rzpCreds['mode'])); ?> MODE
                    </a>
                  <?php endif; ?>
                </div>
              </div>
            </div>
          </div>
          <!-- Container-fluid starts-->
          <div class="container-fluid dashboard-default">
            <!-- Priority Action KPIs -->
            <div class="row mb-2">
              <div class="col-sm-6 col-lg-3">
                <a href="revenue.php" class="text-decoration-none">
                  <div class="card border-start border-success border-4">
                    <div class="card-body py-3">
                      <div class="small text-muted fw-semibold">Verified Razorpay Revenue</div>
                      <h4 class="mb-0 mt-1 text-success"><?php echo lc_h($set['currency'] ?? '₹') . ' ' . number_format($__dashRev, 2); ?></h4>
                    </div>
                  </div>
                </a>
              </div>
              <div class="col-sm-6 col-lg-3">
                <a href="selfie_verification.php?tab=pending" class="text-decoration-none">
                  <div class="card border-start border-warning border-4">
                    <div class="card-body py-3">
                      <div class="small text-muted fw-semibold">Pending Selfie Reviews</div>
                      <h4 class="mb-0 mt-1 text-warning"><?php echo $__dashPendingSelfies; ?></h4>
                    </div>
                  </div>
                </a>
              </div>
              <div class="col-sm-6 col-lg-3">
                <a href="list_report.php?tab=pending" class="text-decoration-none">
                  <div class="card border-start border-danger border-4">
                    <div class="card-body py-3">
                      <div class="small text-muted fw-semibold">Pending Abuse Reports</div>
                      <h4 class="mb-0 mt-1 text-danger"><?php echo $__dashPendingReports; ?></h4>
                    </div>
                  </div>
                </a>
              </div>
              <div class="col-sm-6 col-lg-3">
                <a href="list_payout.php?tab=pending" class="text-decoration-none">
                  <div class="card border-start border-primary border-4">
                    <div class="card-body py-3">
                      <div class="small text-muted fw-semibold">Pending Payout Requests</div>
                      <h4 class="mb-0 mt-1 text-primary"><?php echo $__dashPendingPayouts; ?></h4>
                    </div>
                  </div>
                </a>
              </div>
            </div>
		 
            <div class="row">
             
           <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Interest']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_interest")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/one.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Language']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_language")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/two.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Religion']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_religion")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/three.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Relation_Goal']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from relation_goal")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/four.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			 
			 <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['FAQ']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_faq")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/five.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Plan']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_plan")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/six.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Total_Users']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_user")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/seven.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			   <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Total_Pages']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_page")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/eight.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary">Total Gift<i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_gift")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/eight.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary">Total Package<i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_package")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/eight.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary">Total Male<i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_user where gender='MALE'")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/eight.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary">Total Female<i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_user where gender='FEMALE'")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/eight.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary">Total Fake User<i class="fa fa-circle"> </i></p>
                        <h4><?php echo $dating->query("select * from tbl_user where user_type='FAKE_USER'")->num_rows;?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/eight.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  <div class="col-sm-6 col-lg-3">
                <div class="card o-hidden">
                  <div class="card-header pb-0">
                    <div class="d-flex"> 
                      <div class="flex-grow-1"> 
                        <p class="square-after f-w-600 header-text-primary"><?php echo $lang['Total_Earning']; ?><i class="fa fa-circle"> </i></p>
                        <h4><?php $Earning = $dating->query("select sum(`amount`) as total_earn from plan_purchase_history")->fetch_assoc();
						           echo (empty($Earning['total_earn'])) ? '0'.$set['currency'] : $Earning['total_earn'].$set['currency'];
						?></h4>
                      </div>
                      <div class="d-flex static-widget">
                        <img src="images/dashboard/nine.svg" style="width: 60px;">


                      </div>
                    </div>
                  </div>
                  
                </div>
              </div>
			  
			  
			 
			  
			  
			  
			  
			  
			
			  
			
            
            </div>
	
          </div>
          <!-- Container-fluid Ends-->
        </div>
        <!-- footer start-->
       
      </div>
    </div>
    <!-- latest jquery-->
   <?php require 'inc/Footer.php'; ?>
    <!-- login js-->
  </body>


</html>