import 'package:flutter/material.dart';
import 'package:krishi_smart/core/utils/nepali_transliterator.dart';

/// Type in Roman letters; field shows live Devanagari conversion.
class NepaliRomanTextField extends StatefulWidget {
  const NepaliRomanTextField({
    super.key,
    required this.label,
    this.hint,
    this.nepaliLabel,
    this.onNepaliChanged,
    this.initialNepali,
  });

  final String label;
  final String? hint;
  final String? nepaliLabel;
  final ValueChanged<String>? onNepaliChanged;
  final String? initialNepali;

  @override
  State<NepaliRomanTextField> createState() => _NepaliRomanTextFieldState();
}

class _NepaliRomanTextFieldState extends State<NepaliRomanTextField> {
  final _romanController = TextEditingController();
  final _nepaliController = TextEditingController();
  final _focusNode = FocusNode();
  String _nepali = '';
  @override
  void initState() {
    super.initState();
    if (widget.initialNepali != null && widget.initialNepali!.isNotEmpty) {
      _nepali = widget.initialNepali!;
    }
    _nepaliController.text = _nepali;
    _romanController.addListener(_onRomanChanged);
  }

  void _onRomanChanged() {
    _nepali = NepaliTransliterator.fromRoman(_romanController.text);
    _syncNepaliController();
    widget.onNepaliChanged?.call(_nepali);
    setState(() {});
  }

  void _onNepaliChanged(String value) {
    _nepali = value;
    widget.onNepaliChanged?.call(_nepali);
    setState(() {});
  }

  void _syncNepaliController() {
    if (_nepaliController.text == _nepali) return;
    _nepaliController.value = TextEditingValue(
      text: _nepali,
      selection: TextSelection.collapsed(offset: _nepali.length),
    );
  }

  @override
  void dispose() {
    _romanController.dispose();
    _nepaliController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String get nepaliValue => _nepali;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _romanController,
          focusNode: _focusNode,
          style: theme.textTheme.titleMedium,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint ?? 'Type in Roman (e.g. golbheda)',
            suffixIcon: _nepali.isNotEmpty
                ? Icon(
                    Icons.translate,
                    color: theme.colorScheme.primary,
                    size: 20,
                  )
                : null,
          ),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _nepaliController,
          onChanged: _onNepaliChanged,
          style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: widget.nepaliLabel ?? widget.label,
          ),
          textInputAction: TextInputAction.next,
        ),
      ],
    );
  }
}
