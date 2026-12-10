import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/data.dart';

/// El archivo definitivo sólo listará informes realmente generados.
class PostharvestPage extends ConsumerWidget {
  const PostharvestPage({super.key});
  @override
  Widget build(BuildContext context,WidgetRef ref) {
    final plants=ref.watch(plantsProvider);
    return DefaultTabController(length:2,child:Scaffold(
      appBar:AppBar(title:const Text('Poscosecha'),bottom:const TabBar(tabs:[
        Tab(text:'En proceso'),Tab(text:'Finalizadas'),
      ])),
      body:TabBarView(children:[
        plants.when(
          loading:()=>const Center(child:CircularProgressIndicator()),
          error:(e,_)=>Center(child:Text(friendlyError(e))),
          data:(list){
            final active=list.where((p)=>p['archived_at']!=null && p['cycle_closed_at']==null).toList();
            if(active.isEmpty)return const Center(child:Text('Todavía no hay cultivos en poscosecha.'));
            return ListView(children:[for(final p in active)
              ListTile(leading:const Icon(Icons.grass),title:Text(p['name'] as String),
                subtitle:const Text('Seguimiento posterior al corte'),
                trailing:const Icon(Icons.chevron_right))]);
          }),
        const Center(child:Padding(padding:EdgeInsets.all(24),
          child:Text('Los informes definitivos aparecerán aquí cuando el asistente de cierre PDF esté habilitado y validado.',
          textAlign:TextAlign.center))),
      ]),
    ));
  }
}
