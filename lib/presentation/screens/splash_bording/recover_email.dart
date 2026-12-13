import 'package:dating/core/ui.dart';
import 'package:dating/presentation/widgets/main_button.dart';
import 'package:dating/presentation/widgets/sizeboxx.dart';
import 'package:dating/presentation/widgets/textfield.dart';
import 'package:flutter/material.dart';
import '../../../language/localization/app_localization.dart';
import '../../widgets/other_widget.dart';

class RecoverEmail extends StatefulWidget {
  static const String recoverEmailRoute = "/recoverEmail";
  const RecoverEmail({super.key});

  @override
  State<RecoverEmail> createState() => _RecoverEmailState();
}

class _RecoverEmailState extends State<RecoverEmail> {
  final TextEditingController controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [BackButtons()],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppLocalizations.of(context)?.translate(
                              "Recover your account using your email address") ??
                          "Recover your account using your email address",
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(height: 1.3),
                      textAlign: TextAlign.start,
                    ),
                    const SizBoxH(size: 0.025),
                    TextFieldPro(
                      controller: controller,
                      textalingn: TextAlign.start,
                      inputType: TextInputType.emailAddress,
                      hintText: AppLocalizations.of(context)
                              ?.translate("Example@gmail.com") ??
                          "Example@gmail.com",
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.appColor.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.appColor.withOpacity(0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.mail_outline_rounded,
                          color: AppColors.appColor,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            AppLocalizations.of(context)?.translate(
                                    "We'll email you a link to connect to your account") ??
                                "We'll email you a link to connect to your account",
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: AppColors.appColor,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  MainButton(
                    title: AppLocalizations.of(context)
                            ?.translate("Continue") ??
                        "Continue",
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
