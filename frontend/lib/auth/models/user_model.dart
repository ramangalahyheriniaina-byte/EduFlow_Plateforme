class UserModel {
  final int id;
  final String email;
  final String name;
  final String role;
  final String? photo; // photo de profil (data URL) ou null

  UserModel({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    this.photo,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];

    return UserModel(
      id: idValue is int ? idValue : int.tryParse('$idValue') ?? 0,
      email: (json['email'] ?? '').toString(),
      name: (json['name'] ?? json['full_name'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      photo: (json['photo'] == null || json['photo'].toString().isEmpty)
          ? null
          : json['photo'].toString(),
    );
  }
}