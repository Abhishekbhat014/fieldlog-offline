import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'storage.dart';

void main() => runApp(const Fieldlog());

ThemeData theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xffff6800),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xffff994e) : const Color(0xffaa4000),
        surface: dark ? const Color(0xff151515) : Colors.white,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: dark ? Colors.black : const Color(0xfffaf9f7),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Colors.black : const Color(0xfffaf9f7),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        backgroundColor: const Color(0xffff791f),
        foregroundColor: Colors.black,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}

class Fieldlog extends StatelessWidget {
  const Fieldlog({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Fieldlog',
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    home: const Today(),
  );
}

class Today extends StatefulWidget {
  const Today({super.key});
  @override
  State<Today> createState() => _TodayState();
}

class _TodayState extends State<Today> {
  Store? store;
  List<Visit>? visits;
  bool busy = false, failed = false, localError = false;
  int pending = 0;
  late final Timer timer;
  late final AppLifecycleListener lifecycle;
  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: refresh);
    timer = Timer.periodic(const Duration(seconds: 20), (_) => refresh());
    refresh();
  }

  @override
  void dispose() {
    timer.cancel();
    lifecycle.dispose();
    super.dispose();
  }

  Future<void> read() async {
    final rows = await store!.today();
    final count = (await store!.pending()).length;
    if (mounted) {
      setState(() {
        visits = rows;
        pending = count;
        localError = false;
      });
    }
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      store ??= await Store.open();
      await read();
      try {
        await sync(store!);
        failed = false;
      } catch (_) {
        failed = true;
      }
      await read();
    } catch (_) {
      localError = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => LogVisit(save: store!.save)),
    );
    if (saved != true || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Visit saved on this device')));
    if (busy) {
      try {
        await read();
      } catch (_) {
        if (mounted) setState(() => localError = true);
      }
    } else {
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = visits ?? [];
    final synced = rows.where((r) => r['synced'] == 1).length;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.storefront_rounded, color: Color(0xffff791f)),
            SizedBox(width: 8),
            Text('Fieldlog', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: busy ? null : refresh,
            tooltip: 'Sync now',
            icon: const Icon(Icons.sync),
          ),
          const SizedBox(width: 8),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: FilledButton.icon(
            onPressed: store == null ? null : add,
            icon: const Icon(Icons.add),
            label: const Text('Log visit'),
          ),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: rows.length + 1,
            itemBuilder: (context, index) {
              if (index > 0) return VisitCard(rows[index - 1]);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 18),
                  Text(
                    DateFormat('EEEE, MMMM d').format(DateTime.now()),
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Text(
                    "Today’s visits",
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (localError)
                    const Text('Cannot read local storage. Tap sync to retry.')
                  else if (visits == null)
                    const LinearProgressIndicator()
                  else ...[
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              for (final entry in {
                                'Visits': rows.length,
                                'Synced': synced,
                                'Pending': rows.length - synced,
                              }.entries)
                                Expanded(
                                  child: Column(
                                    children: [
                                      Text(
                                        '${entry.value}',
                                        style: TextStyle(
                                          fontSize: 26,
                                          fontWeight: FontWeight.bold,
                                          color: entry.key == 'Pending'
                                              ? colors.primary
                                              : null,
                                        ),
                                      ),
                                      Text(entry.key),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          if (pending > 0) ...[
                            const Divider(height: 28),
                            Text(
                              busy
                                  ? 'Syncing…'
                                  : failed
                                  ? '$pending saved locally · Retrying automatically'
                                  : '$pending waiting to sync',
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (rows.isEmpty)
                      const Center(
                        child: Column(
                          children: [
                            SizedBox(height: 48),
                            Icon(
                              Icons.storefront_outlined,
                              size: 56,
                              color: Color(0xffff791f),
                            ),
                            SizedBox(height: 14),
                            Text(
                              'No visits yet',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text('Log your first stop, even offline.'),
                          ],
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class VisitCard extends StatelessWidget {
  final Visit row;
  const VisitCard(this.row, {super.key});
  @override
  Widget build(BuildContext context) {
    final done = row['synced'] == 1;
    final colors = Theme.of(context).colorScheme;
    final time = DateTime.fromMillisecondsSinceEpoch(row['visited_ms'] as int);
    return Card.filled(
      color: colors.surface,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    row['shop'] as String,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(DateFormat.jm().format(time)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Text(
                  row['outcome'] as String,
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      done ? Icons.cloud_done_outlined : Icons.schedule,
                      size: 17,
                    ),
                    const SizedBox(width: 5),
                    Text(done ? 'Synced' : 'Pending'),
                  ],
                ),
              ],
            ),
            if (row['photo'] != null) ShopPhoto(row['photo'] as Uint8List),
            if (row['note'] != '')
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(row['note'] as String),
              ),
          ],
        ),
      ),
    );
  }
}

class ShopPhoto extends StatelessWidget {
  const ShopPhoto(this.data, {super.key});
  final Uint8List data;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.memory(
        data,
        width: double.infinity,
        height: 158,
        fit: BoxFit.cover,
        semanticLabel: 'Shop front',
      ),
    ),
  );
}

typedef Save = Future<void> Function(String, String, String, Uint8List?);

class LogVisit extends StatefulWidget {
  final Save save;
  const LogVisit({super.key, required this.save});
  @override
  State<LogVisit> createState() => _LogVisitState();
}

class _LogVisitState extends State<LogVisit> {
  final form = GlobalKey<FormState>();
  String shop = '', note = '';
  String? outcome;
  bool saving = false;
  Uint8List? photo;
  bool picking = false;
  Future<void> attach(ImageSource source) async {
    if (picking || saving) return;
    setState(() => picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        requestFullMetadata: false,
      );
      if (file == null) return;
      final bytes = await FlutterImageCompress.compressWithFile(
        file.path,
        minWidth: 960,
        minHeight: 960,
        quality: 78,
        keepExif: false,
      );
      if (bytes == null || bytes.isEmpty || bytes.length > 750000) {
        throw const FormatException();
      }
      if (mounted) setState(() => photo = bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not attach photo. Try a smaller image.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    form.currentState!.save();
    setState(() => saving = true);
    try {
      await widget.save(shop, outcome!, note, photo);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save. Check storage and try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Log visit')),
      body: SafeArea(
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              TextFormField(
                enabled: !saving,
                decoration: const InputDecoration(
                  labelText: 'Shop name',
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) => v!.trim().isEmpty
                    ? 'Enter a shop name'
                    : v.length > 120
                    ? 'Use up to 120 characters'
                    : null,
                onSaved: (v) => shop = v!.trim(),
              ),
              const SizedBox(height: 24),
              FormField<String>(
                validator: (v) => v == null ? 'Choose an outcome' : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Outcome',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final label in [
                          'Order placed',
                          'Follow up',
                          'No sale',
                          'Closed',
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: field.value == label,
                            onSelected: saving
                                ? null
                                : (_) {
                                    field.didChange(label);
                                    outcome = label;
                                  },
                          ),
                      ],
                    ),
                    if (field.hasError)
                      Text(
                        field.errorText!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                enabled: !saving,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  alignLabelWithHint: true,
                ),
                textCapitalization: TextCapitalization.sentences,
                validator: (v) =>
                    v!.length > 2000 ? 'Use up to 2000 characters' : null,
                onSaved: (v) => note = v!.trim(),
              ),
              const SizedBox(height: 16),
              if (photo != null) ...[
                ShopPhoto(photo!),
                TextButton.icon(
                  onPressed: saving ? null : () => setState(() => photo = null),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove photo'),
                ),
              ] else if (picking)
                const LinearProgressIndicator()
              else
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: saving
                          ? null
                          : () => attach(ImageSource.camera),
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: const Text('Shop photo'),
                    ),
                    TextButton.icon(
                      onPressed: saving
                          ? null
                          : () => attach(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Gallery'),
                    ),
                  ],
                ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: saving || picking ? null : submit,
                child: Text(saving ? 'Saving…' : 'Save visit'),
              ),
              const SizedBox(height: 12),
              const Text(
                'Saved on this phone. Syncs automatically when connected.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
