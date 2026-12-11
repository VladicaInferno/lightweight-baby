import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'exercise_detail.dart';

class LibraryScreen extends StatefulWidget {
  final bool pickMode;
  final bool single;
  const LibraryScreen({super.key, this.pickMode = false, this.single = false});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final st = AppStore.instance;
  String _q = '';
  String? _muscle;
  final List<String> _picked = [];

  List<Exercise> get _list {
    final q = _q.toLowerCase().trim();
    return st.exercises.where((e) {
      if (_muscle != null && e.muscle != _muscle) return false;
      if (q.isNotEmpty && !e.name.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  Future<void> _newExercise() async {
    final name = TextEditingController(text: _q);
    var muscle = _muscle ?? 'Chest';
    var kind = ExKind.weight;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('New exercise'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: muscle,
                  dropdownColor: C.cardHi,
                  decoration: const InputDecoration(labelText: 'Muscle group'),
                  items: [
                    for (final m in muscleGroups)
                      DropdownMenuItem(value: m, child: Text(m)),
                  ],
                  onChanged: (v) => set(() => muscle = v ?? muscle),
                ),
                const SizedBox(height: 12),
                SegmentedButton<ExKind>(
                  segments: const [
                    ButtonSegment(value: ExKind.weight, label: Text('Weight')),
                    ButtonSegment(value: ExKind.bodyweight, label: Text('BW')),
                    ButtonSegment(value: ExKind.time, label: Text('Time')),
                  ],
                  selected: {kind},
                  onSelectionChanged: (s) => set(() => kind = s.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final ex = st.addCustomExercise(name.text.trim(), muscle, kind);
      setState(() {
        if (widget.pickMode) {
          if (widget.single) {
            Navigator.pop(context, [ex.id]);
          } else {
            _picked.add(ex.id);
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final groups = muscleGroups
        .where((m) => st.exercises.any((e) => e.muscle == m))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pickMode ? 'ADD EXERCISES' : 'EXERCISES'),
        actions: [
          IconButton(
            tooltip: 'New exercise',
            onPressed: _newExercise,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      floatingActionButton:
          widget.pickMode && !widget.single && _picked.isNotEmpty
          ? FloatingActionButton.extended(
              backgroundColor: C.red,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.pop(context, _picked),
              icon: const Icon(Icons.check),
              label: Text('Add ${_picked.length}'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                hintText: 'Search exercises',
                prefixIcon: Icon(Icons.search, color: C.text3),
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip(
                  'All',
                  _muscle == null,
                  () => setState(() => _muscle = null),
                ),
                for (final m in groups)
                  _chip(m, _muscle == m, () => setState(() => _muscle = m)),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: TextButton.icon(
                      onPressed: _newExercise,
                      icon: const Icon(Icons.add),
                      label: Text(
                        _q.isEmpty ? 'Create exercise' : 'Create "$_q"',
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 100),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final ex = list[i];
                      final picked = _picked.contains(ex.id);
                      return ListTile(
                        leading: ExThumb(ex, size: 48),
                        title: Text(ex.name),
                        subtitle: Text(
                          '${ex.muscle}${ex.kind == ExKind.bodyweight
                              ? ' · bodyweight'
                              : ex.kind == ExKind.time
                              ? ' · timed'
                              : ''}${ex.custom ? ' · custom' : ''}',
                          style: const TextStyle(color: C.text3),
                        ),
                        trailing: widget.pickMode
                            ? (widget.single
                                  ? const Icon(Icons.chevron_right)
                                  : Icon(
                                      picked
                                          ? Icons.check_circle
                                          : Icons.add_circle_outline,
                                      color: picked ? C.red : C.text3,
                                    ))
                            : const Icon(Icons.chevron_right, color: C.text3),
                        onTap: () {
                          if (!widget.pickMode) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    ExerciseDetailScreen(exerciseId: ex.id),
                              ),
                            );
                          } else if (widget.single) {
                            Navigator.pop(context, [ex.id]);
                          } else {
                            setState(
                              () => picked
                                  ? _picked.remove(ex.id)
                                  : _picked.add(ex.id),
                            );
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String t, bool sel, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(t),
      selected: sel,
      showCheckmark: false,
      selectedColor: C.red,
      labelStyle: TextStyle(
        color: sel ? Colors.white : C.text2,
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) => onTap(),
    ),
  );
}
