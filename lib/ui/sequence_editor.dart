import 'package:cupertino_ui/cupertino_ui.dart';

import '../app/controller.dart';
import '../engine/types.dart';
import 'style.dart';

class SequenceEditor extends StatefulWidget {
  const SequenceEditor(this.controller, {super.key, this.existing});
  final RemoteController controller;
  final String? existing;
  @override
  State<SequenceEditor> createState() => _SequenceEditorState();
}

class _SequenceEditorState extends State<SequenceEditor> {
  late final name = TextEditingController(text: widget.existing ?? '');
  late final steps = <RemoteKey>[
    ...?widget.controller.sequences[widget.existing],
  ];
  String problem = '';
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void save() {
    final title = name.text.trim(), sequences = widget.controller.sequences;
    if (title.isEmpty ||
        steps.isEmpty ||
        (title != widget.existing && sequences.containsKey(title))) {
      setState(
        () => problem = 'Choose a unique name and add at least one key.',
      );
      return;
    }
    sequences.remove(widget.existing);
    sequences[title] = List.unmodifiable(steps);
    widget.controller.persist();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return CupertinoPopupSurface(
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .74,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Program shortcut',
                          style: type(23, s.text, weight: FontWeight.w700),
                        ),
                      ),
                      KeyTile(
                        G.close,
                        'Close shortcut editor',
                        () => Navigator.pop(context),
                        compact: true,
                        iconOnly: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CupertinoTextField(
                    controller: name,
                    maxLength: 32,
                    placeholder: 'Shortcut name',
                    padding: const EdgeInsets.all(12),
                  ),
                  const SizedBox(height: 12),
                  Glass(
                    child: Text(
                      steps.isEmpty
                          ? 'Tap keys below in playback order.'
                          : steps.map((k) => k.label).join(' → '),
                      style: type(14, s.text, height: 1.4),
                    ),
                  ),
                  if (steps.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: KeyTile(
                        G.back,
                        'Undo last key',
                        () => setState(() => steps.removeLast()),
                        compact: true,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 5,
                    runSpacing: 6,
                    children: [
                      for (final key in RemoteKey.values)
                        KeyTile(
                          keyGlyph(key),
                          key.label,
                          steps.length < 12
                              ? () => setState(() => steps.add(key))
                              : null,
                          compact: true,
                        ),
                    ],
                  ),
                  if (problem.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(problem, style: type(13, s.text)),
                    ),
                  const SizedBox(height: 14),
                  ActionBar('Save shortcut', G.check, save, primary: true),
                  if (widget.existing != null) ...[
                    const SizedBox(height: 7),
                    ActionBar('Remove shortcut', G.trash, () {
                      widget.controller.sequences.remove(widget.existing);
                      widget.controller.persist();
                      Navigator.pop(context);
                    }),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
