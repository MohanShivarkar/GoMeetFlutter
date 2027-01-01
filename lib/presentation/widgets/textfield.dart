import 'package:dating/core/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/svg.dart';

class TextFieldPro extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final TextAlign? textalingn;
  final String? suffixIconPath;
  final String? prefixIconIconPath;
  final String? prefix;
  final List<TextInputFormatter>? format;
  final int? maxline;
  final TextInputType? inputType;
  final void Function(String)? onChangee;
  final bool? readOnly;
  final bool? obscureText;
  final void Function()? ontapp;
  final void Function()? surfixOntap;
  final bool? enabledd;
  final Color? svgColor;
  final TextInputAction? textInputAction;
  final void Function(String)? onFieldSubmitted;
  final Iterable<String>? autofillHints;
  const TextFieldPro(
      {super.key,
      required this.controller,
      required this.hintText,
      this.textalingn,
      this.suffixIconPath,
      this.onChangee,
      this.format,
      this.prefix,
      this.inputType,
      this.maxline,
      this.readOnly,
      this.ontapp,
      this.enabledd,
      this.prefixIconIconPath,
      this.surfixOntap,
      this.obscureText,
      this.svgColor,
      this.textInputAction,
      this.onFieldSubmitted,
      this.autofillHints});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      onTap: ontapp ?? () {},
      maxLines: maxline ?? 1,
      obscureText: obscureText ?? false,
      enabled: enabledd ?? true,
      minLines: 1,
      inputFormatters: format ?? [],
      onChanged: onChangee,
      onFieldSubmitted: onFieldSubmitted,
      textInputAction: textInputAction,
      readOnly: readOnly ?? false,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: autofillHints ?? const [],
      style: Theme.of(context).textTheme.bodyMedium,
      controller: controller,
      textAlign: textalingn ?? TextAlign.center,
      textAlignVertical: TextAlignVertical.center,
      keyboardType: inputType ?? TextInputType.text,
      decoration: InputDecoration(
        fillColor: Theme.of(context).cardColor,
          filled: true,
          prefixIcon: prefixIconIconPath?.isNotEmpty ?? false
              ? SizedBox(
                  height: 25,
                  width: 25,
                  child: Center(
                    child: SvgPicture.asset(
                      prefixIconIconPath!,
                      height: 25,
                      width: 25,
                      colorFilter: ColorFilter.mode(Theme.of(context).indicatorColor, BlendMode.srcIn),
                    ),
                  ),
                )
              : null,
          suffixIcon: suffixIconPath?.isNotEmpty ?? false
              ? InkWell(
                  onTap: surfixOntap,
                  child: SizedBox(
                    height: 25,
                    width: 25,
                    child: Center(
                      child: SvgPicture.asset(
                        suffixIconPath!,
                        height: 25,
                        width: 25,
                        colorFilter: ColorFilter.mode(svgColor ?? Theme.of(context).indicatorColor, BlendMode.srcIn),

                      ),
                    ),
                  ),
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: Theme.of(context).dividerTheme.color ??
                  Theme.of(context).dividerColor,
            ),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: Theme.of(context).dividerTheme.color ??
                  Theme.of(context).dividerColor,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: Theme.of(context).dividerTheme.color ??
                  Theme.of(context).dividerColor,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppColors.appColor),
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 15, horizontal: 15),
          hintText: hintText,
          prefix: (prefix != null && prefix!.isNotEmpty) ? Text(prefix!) : null,
          prefixStyle: Theme.of(context).textTheme.bodyMedium,
          hintStyle: Theme.of(context).textTheme.bodySmall),
    );
  }
}
