import 'package:flutter/material.dart';

class SizBoxH extends StatelessWidget {
  final double size;
  const SizBoxH({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    double height = MediaQuery.of(context).size.height;
    return SizedBox(
      height: height * size,
    );
  }
}

class SizBoxW extends StatelessWidget {
  final double size;
  const SizBoxW({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.of(context).size.width.clamp(0.0, 480.0);
    return SizedBox(
      width: width * size,
    );
  }
}
