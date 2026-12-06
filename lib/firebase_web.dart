// Firebase settings for the browser version. These are public by design
// (every web page that uses Firebase shows them); access is guarded by the
// Firestore and Storage rules, which only let you read your own data.
import 'package:firebase_core/firebase_core.dart';

const webFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyBQv2UjxM40cOdfuGyy4IV2Jxf7L9-Oqsw',
  appId: '1:66863913119:web:265652fe2127fca0626aaa',
  messagingSenderId: '66863913119',
  projectId: 'diecast-inventory-72605',
  authDomain: 'diecast-inventory-72605.firebaseapp.com',
  storageBucket: 'diecast-inventory-72605.firebasestorage.app',
);
