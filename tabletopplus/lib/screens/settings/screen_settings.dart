import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/provider_user_profile.dart';
import '../../widgets/navigation/widget_primary_app_bar.dart';

/// Settings focused on actual user preferences and helpful app guidance.
class ScreenSettings extends ConsumerWidget {
  const ScreenSettings({super.key});

  static const routeName = '/settings';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDarkMode = ref.watch(
      providerUserProfile.select((state) => state.profile.isDarkMode),
    );
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: WidgetPrimaryAppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 40),
            children: [
              Text(
                'Make the app yours',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 5),
              Text(
                'Appearance and answers to common tabletop questions.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 25),
              const _SectionHeading(
                icon: Icons.palette_outlined,
                title: 'Appearance',
              ),
              const SizedBox(height: 10),
              Card(
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile.adaptive(
                  secondary: Icon(
                    isDarkMode ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                  ),
                  title: const Text('Dark mode'),
                  subtitle: const Text('Use a darker color scheme across the app'),
                  value: isDarkMode,
                  onChanged: (value) async {
                    final saved = await ref
                        .read(providerUserProfile.notifier)
                        .setDarkMode(value);
                    if (!saved && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not save theme preference.'),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(height: 24),
              const _SectionHeading(
                icon: Icons.help_outline,
                title: 'Frequently asked questions',
              ),
              const SizedBox(height: 10),
              const Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ExpansionTile(
                      leading: Icon(Icons.group_add_outlined),
                      title: Text('How do I invite someone to my table?'),
                      childrenPadding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                      children: [
                        Text('Open your table, share its invite code with your friend, '
                            'and have them choose Join with code from the table library.'),
                      ],
                    ),
                    Divider(height: 1),
                    ExpansionTile(
                      leading: Icon(Icons.auto_stories_outlined),
                      title: Text('What is the difference between notes and pages?'),
                      childrenPadding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                      children: [
                        Text('Sticky notes are short cards on the corkboard. '
                            'Writing Pages in the Notes tab are for longer session logs, '
                            'character histories, or campaign plans.'),
                      ],
                    ),
                    Divider(height: 1),
                    ExpansionTile(
                      leading: Icon(Icons.timeline_outlined),
                      title: Text('How do I connect stickers?'),
                      childrenPadding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                      children: [
                        Text('Select a sticker and tap Connect. Then choose a second '
                            'sticker. Tap a string to change its color, place it '
                            'above or behind stickers, or remove it.'),
                      ],
                    ),
                    Divider(height: 1),
                    ExpansionTile(
                      leading: Icon(Icons.photo_library_outlined),
                      title: Text('Can I add documents and images?'),
                      childrenPadding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                      children: [
                        Text('Use the Board add menu for images, GIFs and PDF pages. '
                            'Open Compendium to search Open5e creatures, spells and items, '
                            'or pin published DM references and Google Docs to the board.'),
                      ],
                    ),
                    Divider(height: 1),
                    ExpansionTile(
                      leading: Icon(Icons.security_outlined),
                      title: Text('Who can edit and delete my stickers?'),
                      childrenPadding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                      children: [
                        Text('You can edit your own stickers. The table owner and '
                            'moderators can also manage shared board content.'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Settings are saved when you change them. No extra Save button is needed.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      );
}
