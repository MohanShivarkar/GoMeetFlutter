import 'package:dating/core/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';

class LoginWithButton extends StatelessWidget {
  final void Function()? onTap;
  final Color? bgColor;
  final Color? textColor;
  final String title;
  final String? iconpath;
  const LoginWithButton({
    super.key,
    this.onTap,
    required this.title,
    this.bgColor,
    this.iconpath,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = Theme.of(context).outlinedButtonTheme.style ??
        OutlinedButton.styleFrom(
          fixedSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        );
    final labelStyle = (Theme.of(context).textTheme.labelMedium ??
            TextStyles.buttonTextStyle)
        .copyWith(color: textColor);

    return ElevatedButton(
      style: baseStyle.copyWith(
        backgroundColor: WidgetStatePropertyAll(bgColor),
      ),
      onPressed: onTap ?? () {},
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          if (iconpath != null && iconpath!.isNotEmpty) ...[
            SvgPicture.asset(iconpath!, height: 22),
            const SizedBox(width: 8),
          ],
          const SizedBox(width: 6),
          Expanded(
            flex: 6,
            child: Text(
              title,
              style: labelStyle,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}
