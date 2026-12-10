import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/data.dart';
import 'cycle_report_service.dart';

final _postharvestPlants=FutureProvider<List<Json>>((ref)async{
  final ws=ref.watch(currentWorkspaceProvider).valueOrNull;
  if(ws==null)return [];
  return List<Json>.from(await db.from('plants')
    .select('id,name,seed_bank,variety,postharvest_stage,cycle_closed_at,cut_at,archived_at')
    .eq('workspace_id',ws['id']).isFilter('deleted_at',null)
    .order('cut_at',ascending:false));
});
final _reports=FutureProvider<List<Json>>((ref)async{
  final uid=db.auth.currentUser?.id;
  if(uid==null)return [];
  return List<Json>.from(await db.from('cycle_reports').select('plant_id,storage_path,created_at')
    .eq('owner_id',uid).order('created_at',ascending:false));
});
const _stages={'manicure':'Manicurado','drying':'Secado',
  'curing':'Curado','complete':'Poscosecha completa'};
const _next={'manicure':'drying','drying':'curing','curing':'complete'};

class PostharvestPage extends ConsumerStatefulWidget {
  const PostharvestPage({super.key});
  @override
  ConsumerState<PostharvestPage> createState()=>_PostharvestState();
}
class _PostharvestState extends ConsumerState<PostharvestPage> {
  bool busy=false;
  String search='';
  void notify(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> advance(Json plant)async{
    final stage=plant['postharvest_stage'] as String? ?? 'manicure';
    final next=_next[stage];
    if(next==null)return;
    final confirm=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Pasar a ${_stages[next]}'),
      content:Text('Confirmá que la etapa anterior de ${plant['name']} terminó. El historial conservará esta transición.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))],
    ));
    if(confirm!=true)return;
    try{
      await db.from('plants').update({'postharvest_stage':next}).eq('id',plant['id']);
      ref.invalidate(_postharvestPlants);
    }catch(e){notify(friendlyError(e));}
  }
  Future<void> finalize(Json plant)async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final draft=await CycleReportService.prepare(plant['id'] as String);
      if(!mounted)return;
      await CycleReportService.preview(draft);
      if(!mounted)return;
      bool checked=false;
      final confirmed=await showDialog<bool>(context:context,barrierDismissible:false,
        builder:(ctx)=>StatefulBuilder(builder:(ctx,rebuild)=>AlertDialog(
          title:const Text('Cierre definitivo e irreversible'),
          content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
            Text('Revisaste el informe de ${plant['name']} con ${draft.photos} fotografías.'),
            const SizedBox(height:10),
            const Text('Después del cierre no podrás corregir los registros ni el PDF. '
              'Las fotos individuales se eliminarán de la nube una vez verificado el informe. '
              'El PDF conserva copias pequeñas; descargá tus originales antes de continuar si los necesitás.'),
            CheckboxListTile(value:checked,contentPadding:EdgeInsets.zero,
              title:const Text('Confirmo que revisé el informe y acepto el cierre irreversible.'),
              onChanged:(v)=>rebuild(()=>checked=v??false)),
          ])),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
            FilledButton(onPressed:checked?()=>Navigator.pop(ctx,true):null,
              child:const Text('Cerrar y archivar'))],
        )));
      if(confirmed!=true||!mounted)return;
      await CycleReportService.finalize(plant['id'] as String,draft);
      ref.invalidate(_postharvestPlants);
      ref.invalidate(_reports);
      if(!mounted)return;
      final download=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('¡Cultivo finalizado!'),
        content:const Text('El PDF definitivo quedó guardado en tu historial. ¿Querés descargarlo ahora?'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Más tarde')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descargar PDF'))],
      ));
      if(download==true)await CycleReportService.preview(draft);
    }catch(e){notify('No se completó el cierre: ${friendlyError(e)}');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> openReport(String path)async{
    try{await CycleReportService.openArchived(path);}
    catch(e){notify('No se pudo abrir el PDF: ${friendlyError(e)}');}
  }
  @override
  Widget build(BuildContext context){
    final plants=ref.watch(_postharvestPlants);
    final reports=ref.watch(_reports).valueOrNull??<Json>[];
    final editable=canEdit(ref.watch(currentWorkspaceProvider).valueOrNull);
    final uid=db.auth.currentUser?.id;
    return DefaultTabController(length:2,child:Scaffold(
      appBar:AppBar(title:const Text('Poscosecha'),
        bottom:const TabBar(tabs:[Tab(text:'En proceso'),Tab(text:'Finalizadas')])),
      body:plants.when(
        loading:()=>const Center(child:CircularProgressIndicator()),
        error:(e,_)=>Center(child:Text(friendlyError(e))),
        data:(all){
          final active=all.where((p)=>p['archived_at']!=null&&p['cycle_closed_at']==null).toList();
          final finished=all.where((p)=>p['cycle_closed_at']!=null).toList();
          final filtered=finished.where((p)=>
            [p['name'],p['seed_bank'],p['variety']].any((v)=>
              v?.toString().toLowerCase().contains(search.toLowerCase())??false)).toList()
            ..sort((a,b)=>(b['cycle_closed_at'] as String).compareTo(a['cycle_closed_at'] as String));
          return TabBarView(children:[
            active.isEmpty
              ?const Center(child:Text('Todavía no hay cultivos en poscosecha.'))
              :ListView(padding:const EdgeInsets.all(16),children:[
                for(final p in active)Card(child:Padding(
                  padding:const EdgeInsets.all(14),child:Column(
                    crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Text(p['name'] as String,style:Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height:4),
                      Text(_stages[p['postharvest_stage']]??'Manicurado'),
                      const SizedBox(height:8),
                      Wrap(spacing:10,children:[
                        OutlinedButton(onPressed:()=>context.push('/plant/${p['id']}'),
                          child:const Text('Ver historial')),
                        if(editable&&_next.containsKey(p['postharvest_stage']))
                          FilledButton(onPressed:busy?null:()=>advance(p),
                            child:const Text('Siguiente etapa')),
                        if(editable&&p['postharvest_stage']=='complete')
                          FilledButton.icon(onPressed:busy?null:()=>finalize(p),
                            icon:const Icon(Icons.picture_as_pdf),
                            label:const Text('Revisar y finalizar')),
                      ]),
                    ]))),
              ]),
            ListView(padding:const EdgeInsets.all(16),children:[
              TextField(onChanged:(v)=>setState(()=>search=v),
                decoration:const InputDecoration(prefixIcon:Icon(Icons.search),
                  labelText:'Buscar por planta, banco o genética')),
              const SizedBox(height:12),
              if(filtered.isEmpty)const Padding(
                padding:EdgeInsets.all(20),child:Text('No hay informes para esta búsqueda.')),
              for(final p in filtered)Card(child:ListTile(
                leading:const Icon(Icons.picture_as_pdf),
                title:Text(p['name'] as String),
                subtitle:Text('${p['seed_bank']??''} · ${p['variety']??''} · '
                  '${(p['cycle_closed_at'] as String).split('T').first}'),
                trailing:const Icon(Icons.download),
                onTap:(){
                  final report=reports.where((r)=>r['plant_id']==p['id']).toList();
                  if(report.isEmpty){notify('No encontramos el informe respaldado.');return;}
                  if(uid==null)return;
                  openReport(report.first['storage_path'] as String);
                },
              )),
            ]),
          ]);
        },
      ),
    ));
  }
}
