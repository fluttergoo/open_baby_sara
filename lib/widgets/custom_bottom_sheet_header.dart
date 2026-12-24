import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class CustomSheetHeader extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final VoidCallback onSave;
  final String saveText;
  final Color backgroundColor;

  const CustomSheetHeader({
    super.key,
    required this.title,
    required this.onBack,
    required this.onSave,
    required this.saveText,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: Colors.deepPurple,
      fontWeight: FontWeight.bold,
      fontSize: 16.sp,
    );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.arrow_back, color: Colors.deepPurple),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          TextButton(
            onPressed: onSave,
            style: TextButton.styleFrom(minimumSize: Size(64.w, 48)),
            child: Text(
              saveText,
              style: style?.copyWith(
                color: Theme.of(context).primaryColor,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
