import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _pwdController;
  late final TextEditingController _confirmPwdController;
  late final GlobalKey<FormState> _formKey;
  bool isTextObscure = true;
  bool isConfirmTextObscure = true;
  bool _isLoading = false;
  final String emailRegex =
      r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$";

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _emailController = TextEditingController();
    _pwdController = TextEditingController();
    _confirmPwdController = TextEditingController();
    _formKey = GlobalKey<FormState>();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _pwdController.dispose();
    _confirmPwdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const Image(
          image: AssetImage('assets/illustrations/pattern1.jpg'),
          fit: BoxFit.cover,
        ),
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const Gap(16),
            Text(
              "Créer un compte",
              style: Theme.of(context).textTheme.displayLarge,
            ),
            Text(
              "Inscrivez-vous pour commencer",
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const Gap(16),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  // Name field
                  Row(
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        width: size.width - 32,
                        height: 56,
                        child: TextFormField(
                          onTapOutside: (event) {
                            FocusManager.instance.primaryFocus?.unfocus();
                          },
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            label: const Text("Nom complet"),
                            prefixIcon: const Icon(Icons.person_outline),
                          ),
                          validator: (text) {
                            if (text == null || text.trim().isEmpty) {
                              return "Entrez votre nom";
                            }
                            if (text.trim().length < 2) {
                              return "Le nom doit contenir au moins 2 caractères";
                            }
                            return null;
                          },
                          controller: _nameController,
                        ),
                      )
                    ],
                  ),
                  // Email field
                  Row(
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        width: size.width - 32,
                        height: 56,
                        child: TextFormField(
                          onTapOutside: (event) {
                            FocusManager.instance.primaryFocus?.unfocus();
                          },
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            label: const Text("E-mail"),
                            prefixIcon: const Icon(Icons.email_outlined),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          validator: (text) {
                            final RegExp emailReg = RegExp(emailRegex);
                            if (text == null || !emailReg.hasMatch(text)) {
                              return "Entrez un e-mail valide";
                            }
                            return null;
                          },
                          controller: _emailController,
                        ),
                      )
                    ],
                  ),
                  // Password field
                  Row(
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        width: size.width - 32,
                        height: 56,
                        child: TextFormField(
                          onTapOutside: (event) {
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() {
                              isTextObscure = true;
                            });
                          },
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffix: IconButton(
                              icon: Icon(
                                !isTextObscure
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () {
                                setState(() {
                                  isTextObscure = !isTextObscure;
                                });
                              },
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            label: const Text("Mot de passe"),
                          ),
                          validator: (text) {
                            if (text == null || text.length < 8) {
                              return "Le mot de passe doit contenir au moins 8 caractères";
                            }
                            return null;
                          },
                          obscureText: isTextObscure,
                          controller: _pwdController,
                        ),
                      )
                    ],
                  ),
                  // Confirm Password field
                  Row(
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        width: size.width - 32,
                        height: 56,
                        child: TextFormField(
                          onTapOutside: (event) {
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() {
                              isConfirmTextObscure = true;
                            });
                          },
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffix: IconButton(
                              icon: Icon(
                                !isConfirmTextObscure
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () {
                                setState(() {
                                  isConfirmTextObscure = !isConfirmTextObscure;
                                });
                              },
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            label: const Text("Confirmer le mot de passe"),
                          ),
                          validator: (text) {
                            if (text != _pwdController.text) {
                              return "Les mots de passe ne correspondent pas";
                            }
                            return null;
                          },
                          obscureText: isConfirmTextObscure,
                          controller: _confirmPwdController,
                        ),
                      )
                    ],
                  ),
                  const Gap(24),
                  // Sign Up Button
                  SizedBox(
                    width: size.width - 32,
                    height: 56,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Theme.of(context).primaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: _isLoading
                          ? null
                          : () {
                              if (_formKey.currentState!.validate()) {
                                signUp();
                              }
                            },
                      child: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: _isLoading
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Text(
                                "S'inscrire",
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const Gap(24),
                  // Already have account
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        "Vous avez déjà un compte ?",
                        style: TextStyle(color: Colors.grey),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                        },
                        child: const Text(
                          "Se connecter",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void signUp() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final AuthResponse res = await Supabase.instance.client.auth.signUp(
        email: _emailController.text.trim(),
        password: _pwdController.text.trim(),
        data: {
          'full_name': _nameController.text.trim(),
        },
      );

      if (res.user != null && mounted) {
        // Check if email confirmation is required
        if (res.user!.identities?.isEmpty ?? true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cet e-mail est déjà utilisé.'),
              backgroundColor: Colors.orange,
            ),
          );
        } else if (res.session == null) {
          // Email confirmation required
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Compte créé ! Vérifiez votre e-mail pour confirmer votre inscription.'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 5),
            ),
          );
          Navigator.of(context).pop(); // Go back to login
        } else {
          // User signed up and logged in directly
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Compte créé avec succès !'),
              backgroundColor: Colors.green,
            ),
          );
          // Navigation is handled automatically by the auth state listener in main.dart
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        String message = 'Erreur lors de l\'inscription';
        if (e.message.contains('already registered')) {
          message = 'Cet e-mail est déjà utilisé';
        } else if (e.message.contains('invalid')) {
          message = 'E-mail invalide';
        } else {
          message = e.message;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }
}
