import 'package:flutter/material.dart';
import '../dashboard/dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {

  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                 minHeight: MediaQuery.of(context).size.height - 40,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [

                  const Icon(
                    Icons.security,
                    size: 100,
                    color: Colors.green,
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    "Smart Guardian",
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 40),

                  TextField(
                    controller: emailController,
                    decoration: const InputDecoration(
                      labelText: "Email",
                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 20),

                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: "Password",
                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 30),

                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DashboardScreen(),
                        ),
                      );
                    },
                    child: const Text("LOGIN"),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // return Scaffold(
    //   body: Padding(
    //     padding: const EdgeInsets.all(20),
    //     child: Column(
    //       mainAxisAlignment: MainAxisAlignment.center,
    //       children: [
    //
    //         const Icon(
    //           Icons.security,
    //           size: 100,
    //           color: Colors.green,
    //         ),
    //
    //         const SizedBox(height: 20),
    //
    //         const Text(
    //           "Smart Guardian",
    //           style: TextStyle(
    //             fontSize: 30,
    //             fontWeight: FontWeight.bold,
    //           ),
    //         ),
    //
    //         const SizedBox(height: 40),
    //
    //         TextField(
    //           controller: emailController,
    //           decoration: const InputDecoration(
    //             labelText: "Email",
    //             border: OutlineInputBorder(),
    //           ),
    //         ),
    //
    //         const SizedBox(height: 20),
    //
    //         TextField(
    //           controller: passwordController,
    //           obscureText: true,
    //           decoration: const InputDecoration(
    //             labelText: "Password",
    //             border: OutlineInputBorder(),
    //           ),
    //         ),
    //
    //         const SizedBox(height: 30),
    //
    //         ElevatedButton(
    //           onPressed: () {
    //             Navigator.push(
    //               context,
    //               MaterialPageRoute(
    //                 builder: (_) => const DashboardScreen(),
    //               ),
    //             );
    //           },
    //           child: const Text("LOGIN"),
    //         )
    //       ],
    //     ),
    //   ),
    // );
  }
}