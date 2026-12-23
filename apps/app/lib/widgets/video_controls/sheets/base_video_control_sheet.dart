import 'package:flutter/material.dart';

import '../../../heisuca/tv/heisuca_tv_painel.dart';
import '../../../utils/platform_detector.dart';
import '../../../widgets/bottom_sheet_page_scaffold.dart';

/// Base class for video control bottom sheets providing common UI structure
class BaseVideoControlSheet extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final Color? iconColor;
  final VoidCallback? onBack;

  const BaseVideoControlSheet({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.iconColor,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final tv = PlatformDetector.isTV();
    final pagina = BottomSheetPageScaffold(
      title: title,
      icon: icon,
      iconColor: iconColor,
      onBack: onBack,
      titleStyle: tv ? PainelDoPlayerTv.titulo : const TextStyle(fontSize: 18, fontWeight: .bold),
      showHeaderBorder: false,
      showHeaderDivider: !tv,
      child: child,
    );
    return tv ? PainelDoPlayerTv(child: pagina) : pagina;
  }
}
