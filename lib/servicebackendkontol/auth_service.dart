import 'dart:convert';
import 'package:http/http.dart' as http;

class AuthService {
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final response = await http.post(
      Uri.parse('http://20.1.20.252:7000/auth/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'username': username,
        'password': password,
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return {
        'token': data['access_token'],
        'user_id': data['id'] ?? 0, // you may need backend to include user id
      };
    } else {
      throw Exception('Login failed: ${response.body}');
    }
  }
}
