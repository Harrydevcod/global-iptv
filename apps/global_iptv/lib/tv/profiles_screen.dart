// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/profiles.dart';
import 'home_nav.dart';
import 'tv_navigation.dart';
import '../l10n/strings.dart';

/// "Quem está a ver?": escolher, criar, editar e remover perfis.
class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({super.key, this.store, this.manage = false});
  final ProfileStore? store;

  /// Abre já em modo de edição (a partir das Definições).
  final bool manage;
  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  ProfileStore get store => widget.store ?? profileStore;
  late bool manage = widget.manage;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    store.load().then((_) {
      if (mounted) setState(() => ready = true);
    });
  }

  Future<void> choose(Profile p) async {
    if (manage) {
      await edit(p);
      return;
    }
    await store.select(p.id);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> edit([Profile? existing]) async {
    final result = await showDialog<_ProfileEdit>(
      context: context,
      builder: (_) => _ProfileDialog(profile: existing),
    );
    if (result == null) return;
    if (result.remove && existing != null) {
      await store.remove(existing.id);
    } else if (existing == null) {
      await store.add(result.name, color: result.color, kids: result.kids);
    } else {
      await store.update(
        existing.copyWith(
          name: result.name.trim().isEmpty ? existing.name : result.name,
          color: result.color,
          kids: result.kids,
        ),
      );
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final profiles = store.profiles;
    final active = store.active.id;
    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton.icon(
            onPressed: () => setState(() => manage = !manage),
            icon: Icon(manage ? Icons.check : Icons.edit_outlined),
            label: Text(manage ? 'Concluído' : 'Gerir perfis'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      manage ? 'Gerir perfis' : tr('Quem está a ver?'),
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 32),
                    Wrap(
                      spacing: 28,
                      runSpacing: 28,
                      alignment: WrapAlignment.center,
                      children: [
                        for (var i = 0; i < profiles.length; i++)
                          _ProfileTile(
                            profile: profiles[i],
                            active: profiles[i].id == active,
                            editing: manage,
                            autofocus: profiles[i].id == active,
                            onTap: () => choose(profiles[i]),
                          ),
                        if (profiles.length < ProfileStore.maxProfiles)
                          _AddTile(onTap: () => edit()),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ProfileTile extends StatefulWidget {
  const _ProfileTile({
    required this.profile,
    required this.active,
    required this.editing,
    required this.onTap,
    this.autofocus = false,
  });
  final Profile profile;
  final bool active, editing, autofocus;
  final VoidCallback onTap;
  @override
  State<_ProfileTile> createState() => _ProfileTileState();
}

class _ProfileTileState extends State<_ProfileTile> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => InkWell(
    autofocus: widget.autofocus,
    borderRadius: BorderRadius.circular(16),
    onFocusChange: (v) => setState(() => focused = v),
    onTap: widget.onTap,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: focused ? tvFocusColor : Colors.transparent,
                width: 3,
              ),
            ),
            child: Stack(
              children: [
                ProfileAvatar(
                  name: widget.profile.name,
                  color: Color(widget.profile.colorValue),
                  kids: widget.profile.kids,
                  size: 112,
                ),
                if (widget.editing)
                  const Positioned.fill(
                    child: ColoredBox(
                      color: Color(0x88000000),
                      child: Icon(Icons.edit, size: 36),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            widget.profile.name,
            style: TextStyle(
              fontWeight: widget.active ? FontWeight.w800 : FontWeight.w500,
              color: focused || widget.active
                  ? Colors.white
                  : const Color(0xffb2bfd2),
            ),
          ),
          if (widget.profile.kids)
            Text(
              tr('Crianças'),
              style: TextStyle(fontSize: 12, color: Color(0xffb2bfd2)),
            ),
        ],
      ),
    ),
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(11),
      child: Column(
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0x55ffffff), width: 2),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Icon(Icons.add, size: 48),
          ),
          const SizedBox(height: 10),
          Text(tr('Adicionar perfil')),
        ],
      ),
    ),
  );
}

class _ProfileEdit {
  const _ProfileEdit(this.name, this.color, this.kids, {this.remove = false});
  final String name;
  final int color;
  final bool kids, remove;
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({this.profile});
  final Profile? profile;
  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final name = TextEditingController(text: widget.profile?.name ?? '');
  late int color = widget.profile?.color ?? 1;
  late bool kids = widget.profile?.kids ?? false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.profile;
    return AlertDialog(
      title: Text(existing == null ? 'Novo perfil' : 'Editar perfil'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(labelText: tr('Nome')),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              children: [
                for (var i = 0; i < profileColors.length; i++)
                  InkWell(
                    onTap: () => setState(() => color = i),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(profileColors[i]),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: i == color ? Colors.white : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Perfil Crianças')),
              subtitle: Text(tr('Mostra só categorias infantis.')),
              value: kids,
              onChanged: (v) => setState(() => kids = v),
            ),
          ],
        ),
      ),
      actions: [
        if (existing != null && existing.id != 'default')
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              _ProfileEdit('', color, kids, remove: true),
            ),
            child: Text(tr('Remover perfil')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, _ProfileEdit(name.text, color, kids)),
          child: Text(tr('Guardar')),
        ),
      ],
    );
  }
}
