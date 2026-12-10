import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/data.dart';

final _reminders=FutureProvider<List<Json>>((ref)async{
  final user=db.auth.currentUser?.id;
  if(user==null)return [];
  return List<Json>.from(await db.from('purchase_reminders').select()
    .eq('user_id',user).isFilter('completed_at',null)
    .order('remind_at',ascending:true));
});

class PurchaseRemindersSection extends ConsumerWidget {
  const PurchaseRemindersSection({super.key});
  Future<void> add(BuildContext context,WidgetRef ref)async{
    final input=TextEditingController();
    DateTime? when;
    final confirmed=await showDialog<bool>(context:context,
      builder:(ctx)=>StatefulBuilder(builder:(ctx,setModal)=>AlertDialog(
        title:const Text('Recordarme comprar producto'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:input,maxLength:160,
            decoration:const InputDecoration(labelText:'Nombre del producto')),
          const SizedBox(height:8),
          OutlinedButton.icon(onPressed:()async{
            final date=await showDatePicker(context:ctx,
              initialDate:DateTime.now().add(const Duration(days:1)),
              firstDate:DateTime.now(),lastDate:DateTime.now().add(const Duration(days:365)));
            if(date==null||!ctx.mounted)return;
            final time=await showTimePicker(context:ctx,
              initialTime:const TimeOfDay(hour:12,minute:0));
            if(time!=null)setModal(()=>when=DateTime(
              date.year,date.month,date.day,time.hour,time.minute));
          },icon:const Icon(Icons.event),
            label:Text(when==null?'Elegir fecha y hora':
              '${when!.day}/${when!.month} ${when!.hour.toString().padLeft(2,'0')}:${when!.minute.toString().padLeft(2,'0')}')),
        ]),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Guardar'))],
      )));
    if(confirmed!=true)return;
    final name=input.text.trim();
    if(name.isEmpty||when==null||when!.isBefore(DateTime.now())){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('Completá el producto y una fecha futura.')));
      return;
    }
    try{
      await db.from('purchase_reminders').insert({
        'user_id':db.auth.currentUser!.id,'product_name':name,
        'remind_at':when!.toUtc().toIso8601String(),
      });
      ref.invalidate(_reminders);
    }catch(e){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text(friendlyError(e))));
    }
  }
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final tasks=ref.watch(_reminders);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[
        Expanded(child:Text('Recordatorios de compra',
          style:Theme.of(context).textTheme.titleMedium)),
        TextButton.icon(onPressed:()=>add(context,ref),
          icon:const Icon(Icons.add),label:const Text('Agregar')),
      ]),
      tasks.when(loading:()=>const LinearProgressIndicator(),
        error:(e,_)=>Text(friendlyError(e)),
        data:(rows)=>rows.isEmpty
          ?const Text('No tenés compras pendientes.')
          :Column(children:[for(final r in rows)ListTile(
            leading:const Icon(Icons.shopping_bag_outlined),
            title:Text(r['product_name'] as String),
            subtitle:Text(r['remind_at']?.toString().split('T').first??''),
            trailing:IconButton(icon:const Icon(Icons.check_circle_outline),
              tooltip:'Marcar como comprado',onPressed:()async{
                await db.from('purchase_reminders').update({
                  'completed_at':DateTime.now().toUtc().toIso8601String(),
                }).eq('id',r['id']);
                ref.invalidate(_reminders);
              }),
          )]),
      ),
    ]);
  }
}
