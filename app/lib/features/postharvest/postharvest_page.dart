import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/data.dart';

final _postharvestPlants=FutureProvider<List<Json>>((ref)async{
  final ws=ref.watch(currentWorkspaceProvider).valueOrNull;
  if(ws==null)return [];
  return List<Json>.from(await db.from('plants')
    .select('id,name,postharvest_stage,cycle_closed_at,cut_at,archived_at')
    .eq('workspace_id',ws['id']).isFilter('deleted_at',null)
    .order('cut_at',ascending:false));
});
const _stages={'manicure':'Manicurado','drying':'Secado',
  'curing':'Curado','complete':'Poscosecha completa'};
const _next={'manicure':'drying','drying':'curing','curing':'complete'};

class PostharvestPage extends ConsumerWidget {
  const PostharvestPage({super.key});
  Future<void> _advance(BuildContext context,WidgetRef ref,Json plant)async{
    final stage=plant['postharvest_stage'] as String? ?? 'manicure';
    final next=_next[stage];
    if(next==null)return;
    final confirm=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Pasar a ${_stages[next]}'),
      content:Text('Confirmá que la etapa anterior de ${plant['name']} fue completada. '
        'El historial conservará la fecha y etapa de la transición.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),
        child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),
          child:const Text('Confirmar transición'))],
    ));
    if(confirm!=true)return;
    try{
      await db.from('plants').update({'postharvest_stage':next}).eq('id',plant['id']);
      ref.invalidate(_postharvestPlants);
    }catch(e){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text(friendlyError(e))));
    }
  }
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final plants=ref.watch(_postharvestPlants);
    final edit=canEdit(ref.watch(currentWorkspaceProvider).valueOrNull);
    return DefaultTabController(length:2,child:Scaffold(
      appBar:AppBar(title:const Text('Poscosecha'),bottom:const TabBar(tabs:[
        Tab(text:'En proceso'),Tab(text:'Finalizadas'),
      ])),
      body:plants.when(
        loading:()=>const Center(child:CircularProgressIndicator()),
        error:(e,_)=>Center(child:Text(friendlyError(e))),
        data:(all){
          final pending=all.where((p)=>p['archived_at']!=null&&p['cycle_closed_at']==null).toList();
          final finalised=all.where((p)=>p['cycle_closed_at']!=null).toList();
          return TabBarView(children:[
            pending.isEmpty
              ?const Center(child:Text('Todavía no hay plantas en poscosecha.'))
              :ListView(padding:const EdgeInsets.all(16),children:[
                for(final plant in pending)
                  Card(child:Padding(padding:const EdgeInsets.all(14),
                    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Text(plant['name'] as String,style:Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height:4),
                      Text(_stages[plant['postharvest_stage']]??'Manicurado'),
                      const SizedBox(height:10),
                      Row(children:[
                        OutlinedButton(onPressed:()=>context.push('/plant/${plant['id']}'),
                          child:const Text('Ver historial')),
                        const Spacer(),
                        if(edit&&_next.containsKey(plant['postharvest_stage']))
                          FilledButton(onPressed:()=>_advance(context,ref,plant),
                            child:const Text('Siguiente etapa')),
                      ]),
                      if(plant['postharvest_stage']=='complete')
                        const Padding(padding:EdgeInsets.only(top:8),
                          child:Text('El cierre irreversible queda pendiente hasta validar la generación y descarga del PDF.',
                            style:TextStyle(fontSize:12))),
                    ]))),
              ]),
            finalised.isEmpty
              ?const Center(child:Padding(padding:EdgeInsets.all(24),
                child:Text('Aquí aparecerán los informes definitivos cuando estén generados y respaldados.',
                  textAlign:TextAlign.center)))
              :ListView(children:[
                  for(final p in finalised)
                    ListTile(leading:const Icon(Icons.picture_as_pdf),
                      title:Text(p['name'] as String),
                      subtitle:const Text('Ciclo cerrado · Solo lectura')),
                ]),
          ]);
        }),
    ));
  }
}
