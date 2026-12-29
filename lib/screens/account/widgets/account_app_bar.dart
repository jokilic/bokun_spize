import 'package:auto_size_text/auto_size_text.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../constants/constants.dart';
import '../../../theme/extensions.dart';
import '../../../util/haptics.dart';

class AccountAppBar extends StatelessWidget {
  final Function() onEditPressed;
  final String? email;
  final String? name;
  final String? userPhoto;

  const AccountAppBar({
    required this.onEditPressed,
    required this.email,
    required this.name,
    required this.userPhoto,
  });

  @override
  Widget build(BuildContext context) => SliverAppBar.large(
    backgroundColor: context.colors.scaffoldBackground,
    elevation: 0,
    scrolledUnderElevation: 0,
    expandedHeight: 192,
    leadingWidth: double.infinity,
    leading: Padding(
      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ///
          /// ICON
          ///
          IconButton(
            onPressed: withLightImpact,
            icon: userPhoto != null
                ? ClipOval(
                    child: CachedNetworkImage(
                      imageUrl: userPhoto!,
                      height: 52,
                      width: 52,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => const PhosphorIcon(
                        PhosphorIconsBold.user,
                        size: 24,
                      ),
                      errorBuilder: (context, error, stackTrace) => const PhosphorIcon(
                        PhosphorIconsBold.user,
                        size: 24,
                      ),
                    ),
                  )
                : const PhosphorIcon(
                    PhosphorIconsBold.user,
                    size: 24,
                  ),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(52),
              minimumSize: const Size.square(52),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.all(8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(100),
              ),
              backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
              foregroundColor: context.colors.account,
              disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
              disabledForegroundColor: context.colors.account,
            ),
          ),
          const SizedBox(width: 14),

          ///
          /// TITLE
          ///
          Flexible(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(100),
                color: context.colors.account.withValues(alpha: 0.05),
              ),
              child: IconButton(
                onPressed: withLightImpact,
                icon: Text(
                  'account'.tr(),
                  style: context.textStyles.appBarTitle.copyWith(
                    color: context.colors.account,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
                style: IconButton.styleFrom(
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                  backgroundColor: Colors.transparent,
                  foregroundColor: context.colors.account,
                  disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                  disabledForegroundColor: context.colors.account,
                ),
              ),
            ),
          ),

          ///
          /// ICON
          ///
          const SizedBox(width: 14),
          IconButton(
            onPressed: onEditPressed,
            icon: const PhosphorIcon(
              PhosphorIconsBold.pencilSimple,
              size: 24,
            ),
            style: IconButton.styleFrom(
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.all(14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(100),
              ),
              backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
              foregroundColor: context.colors.account,
              disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
              disabledForegroundColor: context.colors.account,
            ),
          ),
        ],
      ),
    ),
    flexibleSpace: FlexibleSpaceBar(
      centerTitle: false,
      titlePadding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      title: Align(
        heightFactor: 1,
        widthFactor: 1,
        child: FadingFlexibleTitle(
          email: email,
          name: name,
          userPhoto: userPhoto,
        ),
      ),
    ),
  );
}

class FadingFlexibleTitle extends StatelessWidget {
  final String? email;
  final String? name;
  final String? userPhoto;

  const FadingFlexibleTitle({
    required this.email,
    required this.name,
    required this.userPhoto,
  });

  @override
  Widget build(BuildContext context) {
    final settings = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();

    if (settings == null) {
      return const SizedBox.shrink();
    }

    final delta = settings.maxExtent - settings.minExtent;
    final t = ((settings.currentExtent - settings.minExtent) / delta).clamp(0.0, 1.0);
    final opacity = Curves.easeIn.transform(t);

    final dy = Tween<double>(begin: 8, end: 0).transform(t);

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ///
            /// EMAIL & NAME
            ///
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ///
                  /// EMAIL
                  ///
                  Text(
                    email?.toUpperCase() ?? '--',
                    style: context.textStyles.appBarCaption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),

                  ///
                  /// NAME
                  ///
                  AutoSizeText(
                    name ?? '--',
                    style: context.textStyles.appBarPrimaryValue.copyWith(
                      color: context.colors.account,
                    ),
                    minFontSize: 16,
                    maxFontSize: 32,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
