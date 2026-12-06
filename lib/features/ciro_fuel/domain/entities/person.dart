import 'package:equatable/equatable.dart';

class Person extends Equatable {
  const Person({required this.id, this.name, this.avatarUrl});

  final String id;
  final String? name;
  final String? avatarUrl;

  @override
  List<Object?> get props => [id, name, avatarUrl];
}
