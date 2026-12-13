import 'package:flutter/material.dart';

PreferredSize appbarr(BuildContext context, String title, {Widget? traling}) {
  return PreferredSize(
    preferredSize: const Size.fromHeight(64),
    child: SafeArea(
      bottom: false,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 15.0),
        alignment: Alignment.center,
        child: Row(
          children: [
            Image.asset(
              "assets/Image/appmainLogo1.png",
              height: 44,
              width: 44,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (traling != null) ...[
              const SizedBox(width: 8),
              traling,
            ],
          ],
        ),
      ),
    ),
  );
}
