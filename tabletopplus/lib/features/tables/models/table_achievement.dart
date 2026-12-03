import 'package:cloud_firestore/cloud_firestore.dart';

class TableAchievement {
  const TableAchievement({
    required this.id,
    required this.title,
    required this.body,
    required this.completed,
  });

  final String id;
  final String title;
  final String body;
  final bool completed;

  factory TableAchievement.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    return TableAchievement(
      id: snapshot.id,
      title: data['title'] as String,
      body: data['body'] as String,
      completed: data['completed'] == true,
    );
  }
}
