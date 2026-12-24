import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';
import 'package:open_baby_sara/widgets/custom_check_box_tile.dart';
import 'package:open_baby_sara/widgets/custom_text_form_field.dart';

/// Pick from names the parent saved before (medicines, vaccines) or add one.
/// Returns the chosen names, or null when the dialog was dismissed.
Future<List<String>?> showSavedNamesDialog({
  required BuildContext context,
  required String title,
  required Color color,
  required List<String> selected,
  required Stream<List<String>> names,
  required List<String> initialNames,
  required ValueChanged<String> onAdd,
  required ValueChanged<String> onDelete,
}) {
  return showDialog<List<String>>(
    context: context,
    builder:
        (_) => _SavedNamesDialog(
          title: title,
          color: color,
          selected: selected,
          names: names,
          initialNames: initialNames,
          onAdd: onAdd,
          onDelete: onDelete,
        ),
  );
}

class _SavedNamesDialog extends StatefulWidget {
  final String title;
  final Color color;
  final List<String> selected;
  final Stream<List<String>> names;
  final List<String> initialNames;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onDelete;

  const _SavedNamesDialog({
    required this.title,
    required this.color,
    required this.selected,
    required this.names,
    required this.initialNames,
    required this.onAdd,
    required this.onDelete,
  });

  @override
  State<_SavedNamesDialog> createState() => _SavedNamesDialogState();
}

class _SavedNamesDialogState extends State<_SavedNamesDialog> {
  late final Set<String> _selected = {...widget.selected};
  final _newName = TextEditingController();

  @override
  void dispose() {
    _newName.dispose();
    super.dispose();
  }

  /// Also called on save, so a name that was typed but not added is not lost.
  void _add(Set<String> known) {
    final name = _newName.text.trim();
    if (name.isEmpty) return;
    if (!known.contains(name)) widget.onAdd(name);
    _newName.clear();
    setState(() => _selected.add(name));
  }

  Future<void> _delete(String name) async {
    final confirmed = await confirmDestructive(
      context,
      title: context.tr('delete_name_question', namedArgs: {'name': name}),
      body: context.tr('delete_name_body'),
      confirmLabel: context.tr('yes_delete'),
    );
    if (!confirmed || !mounted) return;
    widget.onDelete(name);
    setState(() => _selected.remove(name));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<String>>(
      stream: widget.names,
      initialData: widget.initialNames,
      builder: (context, snapshot) {
        final saved = snapshot.data!.toSet();
        final all = {...saved, ..._selected};
        return Dialog(
          backgroundColor: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                color: widget.color,
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                alignment: Alignment.center,
                child: Text(widget.title, style: AppText.pageTitle(context)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.all(16.w),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: CustomTextFormField(
                            hintText: context.tr('name'),
                            controller: _newName,
                          ),
                        ),
                        TextButton(
                          onPressed: () => _add(all),
                          child: Text(context.tr('add')),
                        ),
                      ],
                    ),
                    SizedBox(height: 8.h),
                    if (all.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 20.h),
                        child: Text(
                          context.tr('saved_names_empty'),
                          textAlign: TextAlign.center,
                          style: AppText.body(context),
                        ),
                      ),
                    for (final name in all)
                      Row(
                        children: [
                          Expanded(
                            child: customCheckboxTile(
                              label: name,
                              value: _selected.contains(name),
                              onChanged:
                                  (value) => setState(
                                    () =>
                                        value
                                            ? _selected.add(name)
                                            : _selected.remove(name),
                                  ),
                            ),
                          ),
                          if (saved.contains(name))
                            IconButton(
                              tooltip: context.tr('delete'),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: Colors.red,
                              ),
                              onPressed: () => _delete(name),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 12.h),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: Size.fromHeight(48.h),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          context.tr('cancel'),
                          style: AppText.itemTitle(context),
                        ),
                      ),
                    ),
                    Expanded(
                      child: PrimaryButton(
                        label: context.tr('save'),
                        onPressed: () {
                          _add(all);
                          Navigator.pop(context, _selected.toList());
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
