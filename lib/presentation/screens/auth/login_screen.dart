import 'package:dating/Logic/cubits/onBording_cubit/onbording_cubit.dart';
import 'package:dating/Logic/cubits/onBording_cubit/onbording_state.dart';
import 'package:dating/core/otp_service.dart';
import 'package:dating/presentation/screens/BottomNavBar/home_screen.dart';
import 'package:dating/presentation/screens/splash_bording/creat_steps.dart';
import 'package:dating/presentation/screens/splash_bording/onBordingProvider/onbording_provider.dart';
import 'package:dating/presentation/screens/pwa/core_pwa_home_screen.dart';
import 'package:dating/presentation/widgets/main_button.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:dating/presentation/widgets/otp_verification_sheet.dart';
import 'package:dating/presentation/widgets/sizeboxx.dart';
import 'package:dating/presentation/widgets/textfield.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:otp_text_field/otp_field.dart';
import 'package:otp_text_field/otp_field_style.dart';
import 'package:otp_text_field/style.dart';
import 'package:provider/provider.dart';
import '../../../Logic/cubits/auth_cubit/auth_cubit.dart';
import '../../../Logic/cubits/auth_cubit/auth_state.dart';
import '../../../core/ui.dart';
import '../../../language/localization/app_localization.dart';
import '../../widgets/loginwith_button.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  static const String loginRoute = "/loginScreen";

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late OnBordingProvider onBordingProvider;
  @override
  void initState() {
    super.initState();
    BlocProvider.of<OnbordingCubit>(context).smstypeapi(context);
    onBordingProvider = Provider.of<OnBordingProvider>(context,listen: false);
    onBordingProvider.mobileNumber.text = '';
  }


  late OnbordingCubit onbordingCubit;


  int? otpvarable;

  void _openForgotPasswordSheet() {
    showModalBottomSheet(
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      context: context,
      builder: (sheetContext) {
        bool isSending = false;
        String? errorMessage;
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: Padding(
                padding: const EdgeInsets.all(15.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(sheetContext)?.translate("Enter Number") ?? "Enter Number",
                      style: Theme.of(sheetContext).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    IntlPhoneField(
                      initialCountryCode: "IN",
                      keyboardType: TextInputType.number,
                      cursorColor: AppColors.appColor,
                      showCountryFlag: false,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      disableLengthCheck: true,
                      controller: onBordingProvider.mobileNumber,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      dropdownIcon: const Icon(Icons.arrow_drop_down),
                      dropdownTextStyle: Theme.of(sheetContext).textTheme.bodyMedium,
                      style: Theme.of(sheetContext).textTheme.bodyMedium!,
                      onCountryChanged: (value) {
                        onBordingProvider.ccode = onBordingProvider.updateVeriable(value.dialCode);
                      },
                      onChanged: (value) {
                        onBordingProvider.updateNameFiled(
                          controller: onBordingProvider.mobileNumber,
                          value: value.number,
                        );
                      },
                      decoration: InputDecoration(
                        helperText: null,
                        hintText: AppLocalizations.of(sheetContext)?.translate("Mobile Number") ?? "Mobile Number",
                        hintStyle: Theme.of(sheetContext).textTheme.bodyMedium,
                        filled: true,
                        fillColor: Theme.of(sheetContext).cardColor,
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(color: AppColors.appColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: Theme.of(sheetContext).dividerTheme.color ??
                                Theme.of(sheetContext).dividerColor,
                          ),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        border: OutlineInputBorder(
                          borderSide: const BorderSide(),
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      invalidNumberMessage: AppLocalizations.of(sheetContext)?.translate("Please enter your mobile number") ?? "Please enter your mobile number",
                    ),
                    const SizedBox(height: 10),
                    if (errorMessage != null && errorMessage!.isNotEmpty) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.red.withOpacity(0.35)),
                        ),
                        child: Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: MainButton(
                            title: isSending
                                ? "Sending..."
                                : (AppLocalizations.of(sheetContext)?.translate("Continue") ?? "Continue"),
                            onTap: isSending
                                ? () {}
                                : () async {
                                    final mobile = onBordingProvider.mobileNumber.text.trim();
                                    final ccode = onBordingProvider.ccode;
                                    if (mobile.isEmpty) {
                                      setSheetState(() {
                                        errorMessage = "Please enter your mobile number.";
                                      });
                                      return;
                                    }
                                    setSheetState(() {
                                      isSending = true;
                                      errorMessage = null;
                                    });
                                    final otpService = OtpService();
                                    final sendRes = await otpService.sendOtp(
                                      mobile: mobile,
                                      ccode: ccode,
                                      purpose: OtpPurpose.forgotPassword,
                                    );
                                    if (!sheetContext.mounted) return;
                                    setSheetState(() => isSending = false);

                                    if (!sendRes.success) {
                                      setSheetState(() {
                                        errorMessage = sendRes.message.isNotEmpty
                                            ? sendRes.message
                                            : "Unable to send OTP right now.";
                                      });
                                      Fluttertoast.showToast(msg: sendRes.message);
                                      return;
                                    }

                                    Navigator.of(sheetContext).pop();
                                    if (!mounted) return;

                                    if (!sendRes.otpRequired) {
                                      onBordingProvider.newPassWord(context, mobile, ccode);
                                      return;
                                    }

                                    final otpToken = await showOtpVerificationSheet(
                                      context: context,
                                      mobile: mobile,
                                      ccode: ccode,
                                      purpose: OtpPurpose.forgotPassword,
                                      initialSendResult: sendRes,
                                      otpService: otpService,
                                    );
                                    if (!mounted || otpToken == null || otpToken.isEmpty) return;
                                    onBordingProvider.newPassWord(
                                      context,
                                      mobile,
                                      ccode,
                                      otpToken: otpToken,
                                    );
                                  },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    onBordingProvider = Provider.of<OnBordingProvider>(context);
    onbordingCubit = Provider.of<OnbordingCubit>(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        BackButtons(),
                      ],
                    ),
                    const SizBoxH(size: 0.04),
                    Text(
                      AppLocalizations.of(context)?.translate("Sign in") ?? "Sign in",
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizBoxH(size: 0.01),
                    Text(
                      AppLocalizations.of(context)?.translate("Welcome back! Please enter your details.") ?? "Welcome back! Please enter your details.",
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizBoxH(size: 0.04),
                    TextFieldPro(
                        textalingn: TextAlign.start,
                        prefixIconIconPath: "assets/icons/envelope.svg",
                        inputType: TextInputType.text,
                        controller: onBordingProvider.emailLogin,
                        hintText: AppLocalizations.of(context)?.translate("Email or MobileNumber") ?? "Email or MobileNumber"
                    ),
                    const SizBoxH(size: 0.02),
                    TextFieldPro(
                        surfixOntap: () {
                          onBordingProvider.updatebloginPass();
                        },
                        obscureText: onBordingProvider.loginpassObs,
                        textalingn: TextAlign.start,
                        prefixIconIconPath: "assets/icons/unlock.svg",
                        suffixIconPath: onBordingProvider.loginpassObs
                            ? "assets/icons/eye-slash.svg"
                            : "assets/icons/eye.svg",
                        controller: onBordingProvider.passwordLogin,
                        hintText: AppLocalizations.of(context)?.translate("Password") ?? "Password"
                    ),
                    const SizBoxH(size: 0.02),
                    RichText(
                        text: TextSpan(children: [
                      TextSpan(
                          text: AppLocalizations.of(context)?.translate("Forgot password? ") ?? "Forgot password? ",
                          recognizer: TapGestureRecognizer()..onTap = _openForgotPasswordSheet,
                          style: Theme.of(context).textTheme.bodySmall!),
                      TextSpan(
                          text: AppLocalizations.of(context)?.translate("Reset it") ?? "Reset it",
                          recognizer: TapGestureRecognizer()..onTap = _openForgotPasswordSheet,
                          style: Theme.of(context).textTheme.bodySmall!.copyWith(color: AppColors.appColor),
                      ),
                    ])),
                    const SizBoxH(size: 0.04),
                    MainButton(
                      title: AppLocalizations.of(context)?.translate("Sign In") ?? "Sign In",
                      titleColor: Colors.white,
                      bgColor: AppColors.appColor,
                      onTap: () {
                        final cubit = BlocProvider.of<OnbordingCubit>(context, listen: false);
                        if (cubit.state is LoadingState) {
                          return;
                        }
                        final identifier = onBordingProvider.emailLogin.text.trim();
                        final password = onBordingProvider.passwordLogin.text;
                        if (identifier.isEmpty || password.isEmpty) {
                          Fluttertoast.showToast(msg: "Please Enter All Input");
                        } else {
                          cubit.loginWithEmailPass(
                            context: context,
                            mobile: identifier,
                            password: password,
                            ccode: "+91",
                          );
                        }
                      },
                    ),
                    const SizBoxH(size: 0.04),
                    // onbordingCubit.smaTypeApiModel?.socialLoginEnabled == "No" ? const SizedBox() :    LoginWithButton(
                    //     bgColor: Colors.transparent,
                    //     title: AppLocalizations.of(context)?.translate("Connect with Google") ?? "Connect with Google",
                    //     iconpath: "assets/icons/google.svg",textColor: Theme.of(context).indicatorColor,
                    //     onTap: () {
                    //       BlocProvider.of<AuthCubit>(context).signInWithGoogle(context);
                    //     }),
                    // const SizBoxH(size: 0.018),
                    // onbordingCubit.smaTypeApiModel?.socialLoginEnabled == "No" ? const SizedBox() :  LoginWithButton(
                    //   bgColor: Colors.transparent,
                    //   // title: "Connect with Facebook".tr,
                    //   title: AppLocalizations.of(context)?.translate("Connect with Facebook") ?? "Connect with Facebook",
                    //   iconpath: "assets/icons/facebook.svg",
                    //     textColor: Theme.of(context).indicatorColor,
                    //   onTap: () {
                    //     BlocProvider.of<AuthCubit>(context)
                    //         .signInWithFacebook(context);
                    //   },
                    // ),
                    // const SizBoxH(size: 0.018),
                    // onbordingCubit.smaTypeApiModel?.socialLoginEnabled == "No" ? SizedBox() :  LoginWithButton(
                    //   bgColor: Colors.transparent,
                    //   // title: "Connect with Apple".tr,
                    //   title: AppLocalizations.of(context)?.translate("Connect with Apple") ?? "Connect with Apple",
                    //   iconpath: "assets/icons/applelogo.svg",
                    //   textColor: Theme.of(context).indicatorColor,
                    //   onTap: () {
                    //     BlocProvider.of<AuthCubit>(context).signInWithApple(context);
                    //   },
                    // ),
                  ],
                ),
              ),
            ),
            BlocConsumer<OnbordingCubit, OnbordingState>(
                listener: (context, state) {
              if (state is ErrorState) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(state.error)));
              }
              if (state is CompletSteps) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  HomeScreen.homeScrennRoute,
                  (route) => false,
                );
              }
            }, builder: (context, state) {
              if (state is LoadingState) {
                return Center(child: CircularProgressIndicator(color: AppColors.appColor));
              } else {
                return const SizedBox();
              }
            }),
            BlocConsumer<AuthCubit, AuthStates>(
              listener: (context, state) {

              if (state is AuthErrorState) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(state.errorMessage)));
              }

              if (state is AuthLoggedInState) {
                Navigator.pushNamed(context, CreatSteps.creatStepsRoute);
                onBordingProvider.setDataInFildes(state.firebaseuser);
              }

              if (state is AuthUserHomeState) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  HomeScreen.homeScrennRoute,
                  (route) => false,
                );
              }

              },
              builder: (context, state) {

              if(state is AuthLoading) {

                return Center(child: CircularProgressIndicator(color: AppColors.appColor));

              } else {

                return const SizedBox();

              }
            })
          ],
        ),
      ),
    );
  }
}
