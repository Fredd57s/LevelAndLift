package com.level_and_lift.project.adapters.api;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;
import java.security.*;
import java.util.*;
public final class PasswordHash {
    private static final int ITERATIONS=600000;
    public static String encode(String password) {
        byte[] salt=new byte[16];new SecureRandom().nextBytes(salt);
        return "pbkdf2$"+ITERATIONS+"$"+Base64.getEncoder().encodeToString(salt)+"$"+Base64.getEncoder().encodeToString(derive(password,salt,ITERATIONS));
    }
    public static boolean matches(String password,String stored) {
        try {
            String[] parts=stored.split("\\$");
            if(parts.length!=4 || !parts[0].equals("pbkdf2")) return false;
            int count=Integer.parseInt(parts[1]);if(count<100000 || count>2000000)return false;
            return MessageDigest.isEqual(Base64.getDecoder().decode(parts[3]),derive(password,Base64.getDecoder().decode(parts[2]),count));
        }catch(RuntimeException e){return false;}
    }
    private static byte[] derive(String password,byte[] salt,int count) {
        PBEKeySpec spec=new PBEKeySpec(password.toCharArray(),salt,count,256);
        try{return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded();}
        catch(GeneralSecurityException e){throw new IllegalStateException("Password hashing unavailable",e);}
        finally{spec.clearPassword();}
    }
}
