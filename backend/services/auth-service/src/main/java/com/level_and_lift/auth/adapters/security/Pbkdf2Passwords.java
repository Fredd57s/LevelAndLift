package com.level_and_lift.auth.adapters.security;
import com.level_and_lift.auth.ports.outbound.Passwords;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;
import java.security.*;
import java.util.Base64;
public class Pbkdf2Passwords implements Passwords {
    public String encode(String password) {
        byte[] salt=new byte[16]; new SecureRandom().nextBytes(salt);
        return "pbkdf2$600000$"+Base64.getEncoder().encodeToString(salt)+"$"+Base64.getEncoder().encodeToString(derive(password,salt,600000));
    }
    public boolean supported(String stored) {
        try {
            String[] p=stored.split("\\$",-1); int count=Integer.parseInt(p[1]);
            return p.length==4 && p[0].equals("pbkdf2") && count>=100000 && count<=2000000 && Base64.getDecoder().decode(p[2]).length==16 && Base64.getDecoder().decode(p[3]).length==32;
        } catch (RuntimeException e) { return false; }
    }
    public boolean matches(String password,String stored) {
        if (!supported(stored)) return false;
        String[] p=stored.split("\\$");
        return MessageDigest.isEqual(Base64.getDecoder().decode(p[3]),derive(password,Base64.getDecoder().decode(p[2]),Integer.parseInt(p[1])));
    }
    private byte[] derive(String password,byte[] salt,int iterations) {
        var spec=new PBEKeySpec(password.toCharArray(),salt,iterations,256);
        try { return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded(); }
        catch (GeneralSecurityException e) { throw new IllegalStateException("Password hashing unavailable",e); }
        finally { spec.clearPassword(); }
    }
}
