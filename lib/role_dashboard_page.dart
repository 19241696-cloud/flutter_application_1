import 'package:aplikasi_bp_resimen/screens/login_screen.dart';
import 'package:aplikasi_bp_resimen/screens/main_navigation_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class RoleHomePage extends StatelessWidget {
  const RoleHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const LoginScreen();
    }

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFF0F172A),
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFFFACC15)),
            ),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: const Color(0xFF0F172A),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Gagal memuat role: ${snapshot.error}',
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            ),
          );
        }

        final data = snapshot.data?.data() as Map<String, dynamic>?;
        final role =
            (data?['role'] ?? 'personel').toString().toLowerCase().trim();
        final isAdmin = role == 'admin';
        final namaUser = (data?['nama'] ?? '').toString().trim();
        final nrpUser = (data?['nrp'] ?? '').toString().trim();

        return MainNavigationScreen(
          isAdmin: isAdmin,
          userName: namaUser.isNotEmpty
              ? namaUser
              : (isAdmin
                  ? 'Admin SDM Men I'
                  : (user.email ?? 'Personel Men I')),
          userNrp: nrpUser,
          userEmail: user.email ?? '',
          userUid: user.uid,
        );
      },
    );
  }
}