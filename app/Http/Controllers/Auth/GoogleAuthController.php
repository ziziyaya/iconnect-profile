<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use App\Models\User;
use Illuminate\Support\Facades\Auth;

class GoogleAuthController extends Controller
{
    public function handleGoogleLogin(Request $request)
    {
        $email = $request->input('email');

        if (!$email) {
            return response()->json([
                'success' => false,
                'message' => 'Email tidak valid dari Google.'
            ], 400);
        }

        // Cari user berdasarkan email di database
        $user = User::where('email', $email)->first();

        if ($user) {
            // Login user ke sesi Laravel
            Auth::login($user);

            // Tentukan arah halaman berdasarkan role user
            $redirectUrl = '/beranda';
            if ($user->role === 'admin') {
                $redirectUrl = '/beranda-admin';
            } elseif ($user->role === 'superadmin') {
                $redirectUrl = '/beranda-superadmin';
            }

            return response()->json([
                'success' => true,
                'redirect' => url($redirectUrl)
            ]);
        } else {
            return response()->json([
                'success' => false,
                'message' => 'Email belum terdaftar di sistem. Silakan daftar atau hubungi admin.'
            ], 403);
        }
    }
}
