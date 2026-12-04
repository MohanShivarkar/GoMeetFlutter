import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

class Loream extends StatefulWidget {
  final String title;
  final String discription;
  const Loream({super.key, required this.title, required this.discription});

  @override
  State<Loream> createState() => _LoreamState();
}

class _LoreamState extends State<Loream> {
  @override
  Widget build(BuildContext context) {
    final content = widget.discription.trim();
    final safeTitle = widget.title.trim().isEmpty ? 'Information' : widget.title.trim();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
          icon: Icon(
            Icons.arrow_back,
            color: Theme.of(context).indicatorColor,
          ),
        ),
        title: Text(
          safeTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: content.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'This page has no content yet.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: HtmlWidget(
                  content,
                  textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 15,
                        height: 1.5,
                      ),
                ),
              ),
      ),
    );
  }
}
