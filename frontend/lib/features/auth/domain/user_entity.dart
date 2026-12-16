class UserEntity {
  final String id;
  final String username;

  UserEntity({required this.id, required this.username});

  factory UserEntity.fromJson(Map<String, dynamic> json) {
    return UserEntity(id: json['id'], username: json['username']);
  }
}
