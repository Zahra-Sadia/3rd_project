import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ---------------------------------------------------------------------------
// Shared helpers (also used by the Add Expense screen)
// ---------------------------------------------------------------------------

// Icons a category can use. Stored in the database as the icon's code number.
const List<IconData> categoryIcons = [
  Icons.restaurant,
  Icons.directions_bus,
  Icons.receipt_long,
  Icons.shopping_bag_outlined,
  Icons.medical_services_outlined,
  Icons.movie_outlined,
  Icons.school_outlined,
  Icons.home_outlined,
  Icons.phone_android,
  Icons.flight_outlined,
  Icons.pets,
  Icons.card_giftcard,
  Icons.fitness_center,
  Icons.local_cafe_outlined,
  Icons.sell_outlined,
];

// Same colours as the Goals screen: peach, mint, blue, purple, pink, orange.
const List<Color> categoryColors = [
  Color(0xFFE8B8A9),
  Color(0xFF39DDA7),
  Color(0xFF47C8E8),
  Color(0xFFA77BFF),
  Color(0xFFF16DAF),
  Color(0xFFFF895D),
];

// The old, softer colours. Categories saved with them are shown in the
// matching new colour, so nothing has to be edited by hand.
const Map<int, int> _oldToNewColor = {
  0xFFE9A39B: 0xFFE8B8A9, // rose  -> peach
  0xFF75D7B0: 0xFF39DDA7, // mint  -> mint
  0xFFF2B8AE: 0xFFF16DAF, // light rose -> pink
  0xFFB76E79: 0xFFFF895D, // deep rose  -> orange
  0xFFD9C3C0: 0xFFA77BFF, // beige -> purple
  0xFF9FB8E8: 0xFF47C8E8, // blue  -> blue
  0xFFE8D28F: 0xFFFF895D, // gold  -> orange
};

IconData categoryIconFor(dynamic code) {
  if (code is num) {
    for (final icon in categoryIcons) {
      if (icon.codePoint == code.toInt()) return icon;
    }
  }
  return Icons.sell_outlined;
}

Color categoryColorFor(dynamic value) {
  if (value is num) {
    final code = value.toInt();
    return Color(_oldToNewColor[code] ?? code);
  }
  return categoryColors.first;
}

const List<String> _starterNames = [
  'Food',
  'Transport',
  'Bills',
  'Shopping',
  'Health',
  'Entertainment',
];

/// Create or edit a category. Returns true when something was saved.
Future<bool> showCategoryDialog(
  BuildContext context, {
  Map<String, dynamic>? existing,
}) async {
  const background = Color(0xFF08090D);
  const cardLight = Color(0xFF181B22);
  const peach = Color(0xFFE9A39B);
  const muted = Color(0xFFA39A9C);

  final supabase = Supabase.instance.client;
  final nameController = TextEditingController(
    text: existing?['name']?.toString() ?? '',
  );
  var iconIndex = existing == null
      ? 0
      : categoryIcons
            .indexWhere(
              (i) => i.codePoint == (existing['icon'] as num?)?.toInt(),
            )
            .clamp(0, categoryIcons.length - 1);
  var colorIndex = existing == null
      ? 0
      : categoryColors
            .indexWhere(
              (c) => c.value == categoryColorFor(existing['color']).value,
            )
            .clamp(0, categoryColors.length - 1);

  String? nameError; // shown under the name box

  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialog) => AlertDialog(
        backgroundColor: cardLight,
        title: Text(
          existing == null ? 'New category' : 'Edit category',
          style: const TextStyle(color: Colors.white),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                style: const TextStyle(color: Colors.white),
                onChanged: (_) {
                  if (nameError != null) setDialog(() => nameError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Name (e.g. Food)',
                  labelStyle: const TextStyle(color: muted),
                  errorText: nameError,
                  errorStyle: const TextStyle(color: Color(0xFFE58B83)),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.white54),
                  ),
                  errorBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFFE58B83)),
                  ),
                  focusedErrorBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFFE58B83)),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Icon', style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < categoryIcons.length; i++)
                    GestureDetector(
                      onTap: () => setDialog(() => iconIndex = i),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: i == iconIndex
                              ? peach.withOpacity(.2)
                              : background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: i == iconIndex
                                ? peach
                                : const Color(0xFF3A3438),
                          ),
                        ),
                        child: Icon(categoryIcons[i], color: peach, size: 20),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Colour',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: [
                  for (var i = 0; i < categoryColors.length; i++)
                    GestureDetector(
                      onTap: () => setDialog(() => colorIndex = i),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: categoryColors[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i == colorIndex
                                ? Colors.white
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: peach,
              foregroundColor: background,
            ),
            onPressed: () async {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                setDialog(() => nameError = 'Please enter a category name.');
                return;
              }

              final user = supabase.auth.currentUser;
              if (user == null) return;

              final data = {
                'name': name,
                'icon': categoryIcons[iconIndex].codePoint,
                'color': categoryColors[colorIndex].value,
              };

              try {
                if (existing == null) {
                  await supabase.from('categories').insert({
                    ...data,
                    'user_id': user.id,
                    'category_type': 'expense',
                    'planned_amount': 0,
                    'period_key': 'all',
                  });
                } else {
                  await supabase
                      .from('categories')
                      .update(data)
                      .eq('id', existing['id']);
                }
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } catch (e) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('Could not save the category.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );

  return saved == true;
}

/// Asks first, then deletes a category. Past expenses stay in your history
/// and totals (they show as "Other"). Returns true when it was deleted.
Future<bool> confirmDeleteCategory(
  BuildContext context,
  Map<String, dynamic> category,
) async {
  const cardLight = Color(0xFF181B22);
  const muted = Color(0xFFA39A9C);
  const red = Color(0xFFE58B83);

  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: cardLight,
      title: const Text(
        'Delete this category?',
        style: TextStyle(color: Colors.white),
      ),
      content: Text(
        '"${category['name']}" will be removed. Your past expenses stay in '
        'your history and totals, but they will show as "Other".',
        style: const TextStyle(color: muted),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel', style: TextStyle(color: muted)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Delete', style: TextStyle(color: red)),
        ),
      ],
    ),
  );

  if (ok != true) return false;

  try {
    await Supabase.instance.client
        .from('categories')
        .delete()
        .eq('id', category['id']);
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete the category.')),
      );
    }
    return false;
  }
}
