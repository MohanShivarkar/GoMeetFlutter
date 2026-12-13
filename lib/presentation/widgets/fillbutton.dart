import 'package:dating/core/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';

class FillButton extends StatelessWidget {
  final void Function()? onTap;
  final Color? bgColor;
  final String title;
  final String? iconpath;
  const FillButton({
    super.key,
    this.onTap,
    required this.title,
    this.bgColor,
    this.iconpath,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = Theme.of(context).elevatedButtonTheme.style ??
        ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: AppColors.appColor,
          fixedSize: const Size.fromHeight(50),
        );
    final labelStyle = (Theme.of(context).textTheme.labelMedium ??
            TextStyles.buttonTextStyle)
        .copyWith(color: AppColors.white);

    return ElevatedButton(
      style: baseStyle.copyWith(
        backgroundColor: WidgetStatePropertyAll(bgColor ?? AppColors.appColor),
      ),
      onPressed: onTap ?? () {},
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (iconpath != null && iconpath!.isNotEmpty) ...[
            SvgPicture.asset(iconpath!, height: 22),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              title,
              style: labelStyle,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }
}
