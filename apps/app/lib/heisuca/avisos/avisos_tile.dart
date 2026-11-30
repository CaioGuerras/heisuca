import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import 'avisos_service.dart';

class AvisosTile extends StatefulWidget {
  const AvisosTile({super.key, this.service});
  final AvisosService? service;
  @override
  State<AvisosTile> createState() => _AvisosTileState();
}

class _AvisosTileState extends State<AvisosTile> with WidgetsBindingObserver {
  late final service = widget.service ?? AvisosService.instance;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  void _refresh() {
    service.refresh().catchError((Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: service,
    builder: (context, _) => FocusableSwitchListTile(
      secondary: AppIcon(Symbols.notifications_rounded, fill: service.enabled ? 1 : 0),
      title: Text(t.settings.deviceNotices),
      subtitle: Text(t.settings.deviceNoticesDescription),
      value: service.enabled,
      onChanged: service.busy
          ? null
          : (value) async {
              try {
                await service.setEnabled(value);
              } on AvisosFailure catch (e) {
                if (context.mounted) {
                  showErrorSnackBar(
                    context,
                    e.permissionDenied ? t.settings.deviceNoticesPermission : t.settings.deviceNoticesError,
                  );
                }
              }
            },
    ),
  );
}
