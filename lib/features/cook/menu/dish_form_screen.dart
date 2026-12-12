import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/pickers.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../../auth/presentation/validators.dart';
import '../../cooks/data/cook_models.dart';
import '../data/cook_api.dart';

/// Create or edit a dish. Pops `true` when saved.
class DishFormScreen extends ConsumerStatefulWidget {
  const DishFormScreen({super.key, this.dish});
  final Dish? dish;

  @override
  ConsumerState<DishFormScreen> createState() => _DishFormScreenState();
}

class _DishFormScreenState extends ConsumerState<DishFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.dish?.name);
  late final _description = TextEditingController(
    text: widget.dish?.description,
  );
  late final _price = TextEditingController(
    text: widget.dish?.price.round().toString(),
  );
  late final _time = TextEditingController(
    text: (widget.dish?.cookingTime ?? 30).toString(),
  );
  late final _portions = TextEditingController(
    text: (widget.dish?.portionCount ?? 1).toString(),
  );
  late final _calories = TextEditingController(
    text: widget.dish?.calories?.toString(),
  );
  late PreparationType _prep =
      widget.dish?.preparationType ?? PreparationType.fast;
  late bool _available = widget.dish?.isAvailable ?? true;
  PickedUpload? _image;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.dish != null;

  @override
  void dispose() {
    for (final c in [
      _name,
      _description,
      _price,
      _time,
      _portions,
      _calories,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage(bool camera) async {
    final p = await pickImage(camera: camera);
    if (p == null) return;
    final err = validateUpload(p);
    if (err != null) {
      if (mounted) showAppSnack(context, err, error: true);
      return;
    }
    setState(() => _image = p);
  }

  String? _positiveInt(String? v, {int min = 1}) {
    final n = int.tryParse(v ?? '');
    if (n == null) return context.t('l_Required_field');
    return n < min ? context.t('l_Value_min', {'min': min}) : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final draft = DishDraft(
      name: _name.text,
      description: _description.text,
      price: double.parse(_price.text),
      cookingTime: int.parse(_time.text),
      preparationType: _prep,
      portionCount: int.parse(_portions.text),
      calories: int.tryParse(_calories.text),
      isAvailable: _available,
      image: _image,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = ref.read(cookApiProvider);
      _isEdit
          ? await api.updateDish(widget.dish!.id, draft)
          : await api.createDish(draft);
      ref.invalidate(cookDishesProvider);
      ref.invalidate(cookTodayMenuProvider);
      if (mounted) {
        showAppSnack(context, _isEdit ? 'l_Dish_updated' : 'l_Dish_created');
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      setState(() => _error = e.isNetwork ? 'l_Network_error' : e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t(_isEdit ? 'l_Edit_dish' : 'l_New_dish')),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_image != null)
                      Image.file(File(_image!.path), fit: BoxFit.cover)
                    else
                      NetImage(
                        widget.dish?.imageUrl,
                        icon: Icons.add_a_photo_outlined,
                      ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Row(
                        children: [
                          IconButton.filled(
                            tooltip: context.t('l_Take_photo'),
                            onPressed: () => _pickImage(true),
                            icon: const Icon(Icons.photo_camera_outlined),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: context.t('l_Gallery'),
                            onPressed: () => _pickImage(false),
                            icon: const Icon(Icons.photo_library_outlined),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: context.t('l_Dish_name'),
              controller: _name,
              validator: (v) => requiredValidator(context, v),
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: context.t('l_Description'),
              controller: _description,
              maxLines: 3,
              validator: (v) => requiredValidator(context, v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    label: '${context.t('l_Price')}, ₸',
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    validator: (v) => _positiveInt(v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppTextField(
                    label:
                        '${context.t('l_Cooking_time_modal')}, ${context.t('l_Minutes_short')}',
                    controller: _time,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    validator: (v) => _positiveInt(v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    label: context.t('l_Portions'),
                    controller: _portions,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    validator: (v) => _positiveInt(v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppTextField(
                    label: context.t('l_Calories'),
                    controller: _calories,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              context.t('l_Preparation_type'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SegmentedButton<PreparationType>(
              segments: [
                ButtonSegment(
                  value: PreparationType.fast,
                  label: Text(context.t('l_Prep_fast')),
                ),
                ButtonSegment(
                  value: PreparationType.long,
                  label: Text(context.t('l_Prep_long')),
                ),
              ],
              selected: {_prep},
              onSelectionChanged: (v) => setState(() => _prep = v.first),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _available,
              onChanged: (v) => setState(() => _available = v),
              title: Text(context.t('l_Available_for_order')),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              ErrorBanner(_error!),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: PrimaryButton(
          label: context.t('l_Save'),
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }
}

/// Small shared visual for dish rows in cook screens.
class CookDishRow extends StatelessWidget {
  const CookDishRow({super.key, required this.dish, this.trailing, this.onTap});
  final Dish dish;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final description = dish.description?.trim() ?? '';
    final meta = [
      if (dish.cookingTime != null)
        context.t('l_Cooking_time_single', {'min': dish.cookingTime}),
      if (dish.portionCount != null)
        context.t('l_Portions_count', {'count': dish.portionCount}),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        shadowColor: const Color(0x223A2410),
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: 92,
                    height: 92,
                    child: Opacity(
                      opacity: dish.isAvailable ? 1 : 0.5,
                      child: NetImage(dish.imageUrl),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dish.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.subtle,
                          ),
                        ),
                      ],
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          meta,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.subtle,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            formatTenge(dish.price),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryText,
                            ),
                          ),
                          if (!dish.isAvailable)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                              ),
                              child: Text(
                                context.t('l_Unavailable'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
