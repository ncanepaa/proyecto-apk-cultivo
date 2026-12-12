import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SignOutScope;
import 'package:go_router/go_router.dart';
import '../../core/data.dart';
import '../../core/app_lock.dart';
import '../../core/preferences.dart';
import 'purchase_reminders_section.dart';
import '../plants/offline_photo_queue.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});
  @override
  ConsumerState<ProfilePage> createState()=>_ProfileState();
}
class _ProfileState extends ConsumerState<ProfilePage> {
  late final Future<List<Json>> prefs;
  bool saving=false;
  bool deleting=false;
  TimeOfDay? time,quietStart,quietEnd;
  bool? followup;
  int? followupMinutes;
  @override
  void initState(){
    super.initState();
    final uid=db.auth.currentUser?.id;
    prefs=uid==null?Future.value(<Json>[]):db.from('notification_preferences')
      .select('daily_time,followup_enabled,followup_minutes,quiet_start,quiet_end')
      .eq('user_id',uid).then((rows)=>List<Json>.from(rows));
  }
  TimeOfDay parse(String? value,TimeOfDay fallback){
    final m=value?.split(':');
    if(m==null||m.length<2)return fallback;
    return TimeOfDay(hour:int.tryParse(m[0])??fallback.hour,
      minute:int.tryParse(m[1])??fallback.minute);
  }
  String sqlTime(TimeOfDay t)=>
    '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';
  Future<void> _logout()async {
    final userId=db.auth.currentUser?.id;
    final pending=userId==null?0:await OfflinePhotoQueue.countForUser(userId);
    if(!mounted)return;
    final answer=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(pending>0?'Hay $pending registros locales pendientes':'¿Cerrar sesión?'),
      content:Text(pending>0
        ?'Estos registros todavía no están respaldados en Supabase. Si cambiás de teléfono o desinstalás la app podrías perderlos.'
        :'¿Querés cerrar tu sesión de Google?'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,'cancel'),child:const Text('Cancelar')),
        if(pending>0)TextButton(onPressed:()=>Navigator.pop(ctx,'sync'),
          child:const Text('Sincronizar ahora')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,'logout'),
          child:Text(pending>0?'Cerrar igualmente':'Cerrar sesión')),
      ]));
    if(answer=='sync'){
      await OfflinePhotoQueue.syncPending();
      final left=userId==null?0:await OfflinePhotoQueue.countForUser(userId);
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:Text(left==0?'Todos los registros están respaldados.':
          'Quedan $left registros pendientes. Volvé a intentar cuando tengas internet.')));
    }else if(answer=='logout'){
      await db.auth.signOut();
    }
  }

  Future<void> _deleteAccount() async {
    final userId = db.auth.currentUser?.id;
    final pending = userId == null ? 0 : await OfflinePhotoQueue.countForUser(userId);
    if (!mounted) return;
    if (pending > 0) {
      final sync = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hay fotos pendientes de sincronización'),
          content: Text('Tenés $pending registros locales sin respaldo. Sincronizalos antes de eliminar la cuenta para no perderlos.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sincronizar')),
          ],
        ),
      );
      if (sync != true) return;
      await OfflinePhotoQueue.syncPending();
      final remaining = userId == null ? 0 : await OfflinePhotoQueue.countForUser(userId);
      if (!mounted) return;
      if (remaining > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Quedan $remaining fotos pendientes. La cuenta se conserva.')),
        );
        return;
      }
    }

    final phrase = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Eliminar cuenta definitivamente'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Se eliminará tu cuenta. Los espacios que administrás se transferirán a otra persona o se eliminarán si no tienen más miembros. Esta acción no se puede deshacer.'),
              const SizedBox(height: 12),
              TextField(
                controller: phrase,
                decoration: const InputDecoration(labelText: 'Escribí ELIMINAR para continuar'),
                onChanged: (_) => setDialogState(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: phrase.text.trim() == 'ELIMINAR' ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Eliminar cuenta'),
            ),
          ],
        ),
      ),
    );
    phrase.dispose();
    if (confirmed != true) return;

    setState(() => deleting = true);
    try {
      await db.rpc('delete_my_account');
      await db.auth.signOut(scope: SignOutScope.local);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(error))),
      );
    } finally {
      if (mounted) setState(() => deleting = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    final user=db.auth.currentUser;
    return Scaffold(appBar:AppBar(title:const Text('Perfil')),
      body:ListView(padding:const EdgeInsets.all(20),children:[
        ListTile(leading:const Icon(Icons.account_circle),
          title:Text(user?.userMetadata?['full_name']?.toString()??'Mi cuenta'),
          subtitle:Text(user?.email??'Conectado con Google')),
        const Divider(),
        _AppearanceSetting(onSaved: () => ref.invalidate(userSettingsProvider)),
        _UnitsSetting(onSaved: () => ref.invalidate(userSettingsProvider)),
        ListTile(leading:const Icon(Icons.place_outlined),title:const Text('Ubicación y clima'),
          onTap:()=>context.push('/location')),
        ListTile(leading:const Icon(Icons.auto_awesome_outlined),
          title:const Text('Asistente inteligente'),
          subtitle:const Text('Consultas sobre los datos registrados'),
          onTap:()=>context.push('/assistant')),
        ListTile(leading:const Icon(Icons.insights_outlined),
          title:const Text('Estadísticas'),
          subtitle:const Text('Actividad y seguimiento de los últimos días'),
          onTap:()=>context.push('/stats')),
        ListTile(leading:const Icon(Icons.group_outlined),
          title:const Text('Miembros del espacio'),
          subtitle:const Text('Invitar y administrar el acceso compartido'),
          onTap:()=>context.push('/workspace')),
        ListTile(leading:const Icon(Icons.science_outlined),
          title:const Text('Productos del espacio'),
          subtitle:const Text('Nombres y notas para tus actividades'),
          onTap:()=>context.push('/products')),
        ListTile(leading:const Icon(Icons.notifications_outlined),
          title:const Text('Centro de notificaciones'),
          onTap:()=>context.push('/notifications')),
        ListTile(leading:const Icon(Icons.cloud_upload_outlined),
          title:const Text('Sincronizar registros'),
          onTap:()async{
            await OfflinePhotoQueue.syncPending();
            final userId=db.auth.currentUser?.id;
            final n=userId==null?0:await OfflinePhotoQueue.countForUser(userId);
            if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content:Text(n==0?'Todo sincronizado':'Quedan $n registros pendientes.')));
          }),
        const SizedBox(height:14),
        Text('Horarios generales',style:Theme.of(context).textTheme.titleMedium),
        const SizedBox(height:8),
        FutureBuilder<List<Json>>(future:prefs,builder:(ctx,snapshot){
          if(!snapshot.hasData)return const LinearProgressIndicator();
          final d=snapshot.data!.isEmpty?<String,dynamic>{}:snapshot.data!.first;
          final at=time??parse(d['daily_time']?.toString(),const TimeOfDay(hour:20,minute:0));
          final qStart=quietStart??parse(d['quiet_start']?.toString(),const TimeOfDay(hour:23,minute:0));
          final qEnd=quietEnd??parse(d['quiet_end']?.toString(),const TimeOfDay(hour:8,minute:0));
          final enabled=followup??(d['followup_enabled'] as bool? ?? true);
          final delay=followupMinutes??(d['followup_minutes'] as int? ??60);
          return Column(children:[
            ListTile(title:const Text('Primer aviso'),
              subtitle:Text(at.format(context)),trailing:const Icon(Icons.schedule),
              onTap:()async{
                final v=await showTimePicker(context:context,initialTime:at);
                if(v!=null)setState(()=>time=v);
              }),
            SwitchListTile(title:const Text('Segundo aviso si queda pendiente'),
              value:enabled,onChanged:(v)=>setState(()=>followup=v)),
            if(enabled)ListTile(title:const Text('Intervalo hasta el segundo aviso'),
              subtitle:Text('$delay minutos'),
              trailing:DropdownButton<int>(
                value:delay,
                items:[30,60,120,240].map((v)=>DropdownMenuItem(
                  value:v,child:Text('$v min'))).toList(),
                onChanged:(v)=>setState(()=>followupMinutes=v)),
            ),
            const Divider(),
            const ListTile(title:Text('Horario de descanso'),
              subtitle:Text('Los avisos ordinarios se posponen. Las alertas meteorológicas importantes pueden notificarse.')),
            ListTile(title:const Text('Comienza'),subtitle:Text(qStart.format(context)),
              onTap:()async{
                final v=await showTimePicker(context:context,initialTime:qStart);
                if(v!=null)setState(()=>quietStart=v);
              }),
            ListTile(title:const Text('Termina'),subtitle:Text(qEnd.format(context)),
              onTap:()async{
                final v=await showTimePicker(context:context,initialTime:qEnd);
                if(v!=null)setState(()=>quietEnd=v);
              }),
            FilledButton(onPressed:saving?null:()async{
              if(user==null)return;
              setState(()=>saving=true);
              try{
                await db.from('notification_preferences').upsert({
                  'user_id':user.id,'daily_time':sqlTime(at),
                  'followup_enabled':enabled,'followup_minutes':delay,
                  'quiet_start':sqlTime(qStart),'quiet_end':sqlTime(qEnd),
                },onConflict:'user_id');
                if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content:Text('Preferencias guardadas.')));
              }catch(_){
                if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content:Text('No se pudieron guardar las preferencias.')));
              }finally{if(mounted)setState(()=>saving=false);}
            },child:Text(saving?'Guardando...':'Guardar preferencias')),
          ]);
        }),
        const Divider(height:32),
        const PurchaseRemindersSection(),
        const Divider(height:32),
        if(user!=null)FutureBuilder<bool>(
          future:DeviceLockSettings.enabled(user.id),
          builder:(ctx,snapshot)=>SwitchListTile(
            secondary:const Icon(Icons.fingerprint),
            title:const Text('Bloqueo al abrir la aplicación'),
            subtitle:const Text('Huella, rostro o PIN del dispositivo, sin almacenar biometría.'),
            value:snapshot.data??false,
            onChanged:(v)async{
              if(v){
                final approved=await DeviceLockSettings.authenticate();
                if(!approved){if(mounted)ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content:Text('No se pudo activar: el dispositivo no confirmó la identidad.')));return;}
              }
              await DeviceLockSettings.set(user.id,v);
              if(mounted)setState((){});
            },
          ),
        ),
        ListTile(leading:const Icon(Icons.logout),title:const Text('Cerrar sesión'),
          onTap:_logout),
        ListTile(
          leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
          title: const Text('Eliminar cuenta', style: TextStyle(color: Colors.red)),
          subtitle: const Text('Eliminación permanente de la cuenta y los datos asociados'),
          trailing: deleting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
          enabled: !deleting,
          onTap: deleting ? null : _deleteAccount,
        ),
      ]));
  }
}

class _AppearanceSetting extends ConsumerWidget {
  const _AppearanceSetting({required this.onSaved});
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(userSettingsProvider);
    final selected = switch (settings.valueOrNull?['theme']) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    return ListTile(
      leading: const Icon(Icons.contrast_outlined),
      title: const Text('Apariencia'),
      subtitle: const Text('Se guarda en tu cuenta y se aplica en tus dispositivos'),
      trailing: settings.isLoading
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : DropdownButton<ThemeMode>(
              value: selected,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: ThemeMode.system, child: Text('Sistema')),
                DropdownMenuItem(value: ThemeMode.light, child: Text('Claro')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('Oscuro')),
              ],
              onChanged: settings.hasError ? null : (mode) async {
                final userId = db.auth.currentUser?.id;
                if (mode == null || userId == null) return;
                try {
                  await db.from('user_settings').upsert({
                    'user_id': userId,
                    'theme': mode.name,
                  }, onConflict: 'user_id');
                  onSaved();
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(friendlyError(error))),
                    );
                  }
                }
              },
            ),
    );
  }
}

class _UnitsSetting extends ConsumerWidget {
  const _UnitsSetting({required this.onSaved});
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(userSettingsProvider);
    final selected = settings.valueOrNull?['units'] == 'imperial'
        ? 'imperial'
        : 'metric';
    return ListTile(
      leading: const Icon(Icons.straighten_outlined),
      title: const Text('Unidades de medida'),
      subtitle: const Text('Solo cambia cómo se muestran. Los datos se guardan en sistema métrico.'),
      trailing: settings.isLoading
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : DropdownButton<String>(
              value: selected,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 'metric', child: Text('Métricas')),
                DropdownMenuItem(value: 'imperial', child: Text('Imperiales')),
              ],
              onChanged: settings.hasError ? null : (units) async {
                final userId = db.auth.currentUser?.id;
                if (units == null || userId == null) return;
                try {
                  await db.from('user_settings').upsert({
                    'user_id': userId,
                    'units': units,
                  }, onConflict: 'user_id');
                  onSaved();
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(friendlyError(error))),
                    );
                  }
                }
              },
            ),
    );
  }
}


