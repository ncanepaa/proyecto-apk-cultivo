import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/data.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});
  @override
  ConsumerState<ProfilePage> createState()=>_ProfileState();
}
class _ProfileState extends ConsumerState<ProfilePage> {
  bool saving=false;
  TimeOfDay? time;
  bool? followup;
  String? error;
  @override
  Widget build(BuildContext context) {
    final user=db.auth.currentUser;
    return Scaffold(appBar:AppBar(title:const Text('Perfil')),
      body:ListView(padding:const EdgeInsets.all(20),children:[
        ListTile(leading:const Icon(Icons.account_circle),
          title:Text(user?.userMetadata?['full_name']?.toString()??'Mi cuenta'),
          subtitle:Text(user?.email??'Conectado con Google')),
        const Divider(),
        ListTile(leading:const Icon(Icons.place_outlined),title:const Text('Ubicación y clima'),
          onTap:()=>context.push('/location')),
        ListTile(leading:const Icon(Icons.notifications),title:const Text('Centro de notificaciones'),
          onTap:()=>context.push('/notifications')),
        const SizedBox(height:8),
        const Text('Horario de actividades',style:TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:6),
        FutureBuilder<List<Map<String,dynamic>>>(
          future:db.from('notification_preferences')
            .select('daily_time,followup_enabled').eq('user_id',user!.id),
          builder:(ctx,snapshot){
            if(!snapshot.hasData)return const LinearProgressIndicator();
            final data=snapshot.data!.isEmpty?<String,dynamic>{}:snapshot.data!.first;
            final hour=(data['daily_time']?.toString()??'20:00').split(':');
            final effective=time??TimeOfDay(hour:int.tryParse(hour[0])??20,minute:hour.length>1?int.tryParse(hour[1])??0:0);
            final enabled=followup??(data['followup_enabled'] as bool? ?? true);
            return Column(children:[
              ListTile(title:const Text('Primer recordatorio'),subtitle:Text(effective.format(context)),
                trailing:const Icon(Icons.schedule),onTap:()async{
                  final t=await showTimePicker(context:context,initialTime:effective);
                  if(t!=null)setState(()=>time=t);
                }),
              SwitchListTile(title:const Text('Segundo recordatorio'),
                value:enabled,onChanged:(v)=>setState(()=>followup=v)),
              FilledButton(onPressed:saving?null:()async{
                setState(()=>saving=true);
                try{
                  final hh=effective.hour.toString().padLeft(2,'0');
                  final mm=effective.minute.toString().padLeft(2,'0');
                  await db.from('notification_preferences').upsert({
                    'user_id':user.id,'daily_time':'$hh:$mm','followup_enabled':enabled,
                  },onConflict:'user_id');
                  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Preferencias guardadas.')));
                }catch(_){
                  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudieron guardar las preferencias.')));
                }finally{if(mounted)setState(()=>saving=false);}
              },child:Text(saving?'Guardando...':'Guardar preferencias')),
            ]);
          }),
        const Divider(height:36),
        const ListTile(leading:Icon(Icons.lock_outline),
          title:Text('Bloqueo biométrico opcional'),
          subtitle:Text('Pendiente de integración con seguridad nativa del dispositivo.')),
        ListTile(leading:const Icon(Icons.logout),title:const Text('Cerrar sesión'),onTap:()async{
          final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
            title:const Text('¿Cerrar sesión?'),
            content:const Text('Antes de salir, verificá que no tengas fotografías o actividades pendientes de sincronizar.'),
            actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancelar')),
              FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Cerrar sesión'))]));
          if(ok==true)await db.auth.signOut();
        }),
      ]));
  }
}
