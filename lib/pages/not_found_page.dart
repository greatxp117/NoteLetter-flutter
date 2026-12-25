import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';
import '../widgets/kit/kit_text.dart';

class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = isDark ? AppColors.primaryDark : AppColors.primary;

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '404',
              style: KitText.title(context,
                  role: SerifRole.display,
                  fontSize: 80,
                  color: primary.withValues(alpha: 0.3)),
            ),
            const SizedBox(height: 8),
            Text(
              'Page not found',
              style: KitText.title(context,
                  role: SerifRole.heading,
                  fontSize: 24,
                  color: theme.colorScheme.onSurface),
            ),
            const SizedBox(height: 8),
            Text(
              'The page you\'re looking for doesn\'t exist.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForeground,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go('/'),
              style: FilledButton.styleFrom(backgroundColor: primary),
              child: const Text('Go to Dashboard'),
            ),
          ],
        ),
      ),
    );
  }
}
