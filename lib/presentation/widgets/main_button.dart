import 'package:dating/core/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';

class MainButton extends StatelessWidget {
  final void Function()? onTap;
  final Color? bgColor;
  final String title;
  final Color? titleColor;
  final String? iconpath;
  final double? radius;
  const MainButton({
    super.key,
    this.onTap,
    required this.title,
    this.bgColor,
    this.iconpath,
    this.titleColor,
    this.radius,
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
        .copyWith(color: titleColor ?? AppColors.white);

    return ElevatedButton(
      style: baseStyle.copyWith(
        backgroundColor: WidgetStatePropertyAll(bgColor ?? AppColors.appColor),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius ?? 12),
          ),
        ),
      ),
      onPressed: onTap ?? () {},
      child: Row(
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
