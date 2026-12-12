import 'dart:convert';
import 'dart:typed_data';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data.dart';
import '../../core/theme.dart';

final _statsProvider = FutureProvider<Json?>((ref) async {
  final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
  if (ws == null) return null;
  final since = DateTime.now().subtract(const Duration(days: 30));
  final ev = List<Json>.from(await db.from('schedule_events').select('status, scheduled_date').eq('workspace_id', ws['id']).isFilter('deleted_at', null)
      .gte('scheduled_date', isoDay(since)).lte('scheduled_date', isoDay(DateTime.now())));
  final act = List<Json>.from(await db.from('activity_records').select('effective_date, kind').eq('workspace_id', ws['id']).isFilter('voided_at', null).gte('effective_date', isoDay(DateTime.now().subtract(const Duration(days: 13)))));
  final plants = List<Json>.from(await db.from('plants').select('archived_at').eq('workspace_id', ws['id']).isFilter('deleted_at', null));
  int c(String s) => ev.where((e) => e['status'] == s).length;
  return {'done': c('done'), 'overdue': c('overdue'), 'pending': c('pending') + c('rescheduled'), 'total': ev.length, 'activity': act,
    'active': plants.where((p) => p['archived_at'] == null).length, 'archived': plants.where((p) => p['archived_at'] != null).length};
});

class StatsPage extends ConsumerWidget {
  const StatsPage({super.key});

  Future<void> _exportCsv(BuildContext context, Json data, String workspaceName) async {
    final now = DateTime.now();
    final activities = List<Json>.from(data['activity']);
    String cell(Object? value) => '"${(value?.toString() ?? '').replaceAll('"', '""')}"';
    final rows = <List<Object?>>[
      ['Cultivo Control · Estadísticas'],
      ['Espacio', workspaceName],
      ['Generado', isoDay(now)],
      ['Indicador', 'Cantidad'],
      ['Plantas activas', data['active']],
      ['Plantas archivadas', data['archived']],
      ['Actividades realizadas (30 días)', data['done']],
      ['Actividades vencidas (30 días)', data['overdue']],
      ['Actividades pendientes (30 días)', data['pending']],
      [],
      ['Actividades registradas (últimos 14 días)'],
      ['Fecha', 'Tipo'],
      ...activities.map((activity) => [
        activity['effective_date'],
        activity['kind'],
      ]),
    ];
    final csv = '\uFEFF${rows.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n';
    try {
      await Share.shareXFiles(
        [XFile.fromData(
          Uint8List.fromList(utf8.encode(csv)),
          mimeType: 'text/csv',
          name: 'cultivo-control-estadisticas-${isoDay(now)}.csv',
        )],
        subject: 'Estadísticas de Cultivo Control',
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error))),
        );
      }
    }
  }

  Future<void> _export(BuildContext context, Json data, String workspaceName) async {
    final pdf = pw.Document();
    final activities = List<Json>.from(data['activity']);
    final byKind = <String, int>{};
    for (final activity in activities) {
      final kind = activity['kind'] as String? ?? 'custom';
      byKind[kind] = (byKind[kind] ?? 0) + 1;
    }
    final now = DateTime.now();
    String pct(int count, int total) => total == 0 ? 'Sin datos' : '${(count * 100 / total).toStringAsFixed(0)}%';
    final done = data['done'] as int;
    final overdue = data['overdue'] as int;
    final closed = done + overdue;
    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (pdfContext) => [
        pw.Header(level: 0, child: pw.Text('Cultivo Control · Informe de actividad')),
        pw.Text('Espacio: $workspaceName'),
        pw.Text('Generado: ${now.day}/${now.month}/${now.year}'),
        pw.SizedBox(height: 16),
        pw.Text('Resumen de los últimos 30 días', style: pw.Theme.of(pdfContext).header2),
        pw.TableHelper.fromTextArray(
          headers: const ['Indicador', 'Resultado'],
          data: [
            ['Cumplimiento de tareas cerradas', pct(done, closed)],
            ['Actividades realizadas', '$done'],
            ['Actividades vencidas', '$overdue'],
            ['Actividades pendientes', '${data['pending']}'],
            ['Plantas activas', '${data['active']}'],
            ['Plantas archivadas', '${data['archived']}'],
          ],
        ),
        pw.SizedBox(height: 18),
        pw.Text('Actividades registradas en los últimos 14 días', style: pw.Theme.of(pdfContext).header2),
        if (byKind.isEmpty)
          pw.Paragraph(text: 'No hay actividades registradas en este período.')
        else
          pw.TableHelper.fromTextArray(
            headers: const ['Tipo', 'Cantidad'],
            data: byKind.entries.map((entry) => [entry.key, '${entry.value}']).toList(),
          ),
        pw.SizedBox(height: 16),
        pw.Paragraph(
          text: 'Este informe resume registros de la aplicación. No es una recomendación ni una evaluación profesional de las plantas.',
        ),
      ],
    ));
    try {
      await Printing.layoutPdf(
        name: 'cultivo-control-estadisticas-${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.pdf',
        onLayout: (_) => pdf.save(),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error))),
        );
      }
    }
  }
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(_statsProvider);
    final workspace = ref.watch(currentWorkspaceProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Estadísticas'), actions: [
        if (s.valueOrNull != null)
          IconButton(
            tooltip: 'Exportar datos CSV',
            onPressed: workspace == null ? null : () => _exportCsv(context, s.valueOrNull!, workspace['name'] as String),
            icon: const Icon(Icons.table_view_outlined),
          ),
        if (s.valueOrNull != null)
          IconButton(
            tooltip: 'Exportar informe PDF',
            onPressed: workspace == null ? null : () => _export(context, s.valueOrNull!, workspace['name'] as String),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
      ]),
      body: s.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (d) {
          if (d == null) return const SizedBox();
          final due = (d['done'] as int) + (d['overdue'] as int);
          final pct = due == 0 ? null : ((d['done'] as int) * 100 / due);
          final perDay = <String, int>{};
          for (final a in List<Json>.from(d['activity'])) { perDay[a['effective_date']] = (perDay[a['effective_date']] ?? 0) + 1; }
          final days = List.generate(14, (i) => DateTime.now().subtract(Duration(days: 13 - i)));
          return ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              Expanded(child: _kpi('Cumplimiento (30 días)', pct == null ? '–' : '${pct.toStringAsFixed(0)}%', CC.emerald)),
              const SizedBox(width: 10), Expanded(child: _kpi('Plantas activas', '${d['active']}', CC.emeraldSoft)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _kpi('Realizadas', '${d['done']}', CC.green)), const SizedBox(width: 10),
              Expanded(child: _kpi('Pendientes', '${d['pending']}', CC.yellow)), const SizedBox(width: 10),
              Expanded(child: _kpi('Vencidas', '${d['overdue']}', CC.red)),
            ]),
            const SizedBox(height: 20),
            const Text('Actividades registradas (últimos 14 días)', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            SizedBox(height: 200, child: BarChart(BarChartData(
              borderData: FlBorderData(show: false), gridData: const FlGridData(drawVerticalLine: false),
              titlesData: FlTitlesData(topTitles: const AxisTitles(), rightTitles: const AxisTitles(),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, interval: 1)),
                bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) => Text('${days[v.toInt()].day}', style: const TextStyle(fontSize: 10))))),
              barGroups: [for (var i = 0; i < days.length; i++) BarChartGroupData(x: i, barRods: [BarChartRodData(toY: (perDay[isoDay(days[i])] ?? 0).toDouble(), color: CC.emerald, width: 12, borderRadius: BorderRadius.circular(4))])],
            ))),
            const SizedBox(height: 14),
            Text('Plantas archivadas: ${d['archived']}', style: const TextStyle(color: CC.gray)),
          ]);
        },
      ),
    );
  }

  Widget _kpi(String l, String v, Color c) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: c)), const SizedBox(height: 2), Text(l, style: const TextStyle(fontSize: 12, color: CC.gray))])));
}


