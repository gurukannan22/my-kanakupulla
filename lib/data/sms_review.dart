import 'package:flutter/services.dart';
import '../domain/money.dart';
import 'statements.dart';

Future<List<StatementLine>> readSmsCandidates({required bool askPermission})async{
 final rows=await const MethodChannel('kanakupulla/sms').invokeListMethod<dynamic>(askPermission?'review':'scanIfAllowed')??[];
 return [for(final row in rows)if(parseRupees(row['amount']) case final int p) StatementLine('sms-${row['date']}-${row['id']}',DateTime.fromMillisecondsSinceEpoch(row['date']),row['income']?'SMS credit':'SMS debit',row['income']?p:-p)];
}
