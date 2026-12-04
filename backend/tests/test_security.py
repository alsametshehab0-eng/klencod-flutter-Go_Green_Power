from app.core.security import hash_password, verify_password

def test_argon2_password_hashing():
    hashed=hash_password('a-long-test-password-123')
    assert hashed.startswith('$argon2id$')
    assert verify_password('a-long-test-password-123',hashed)
    assert not verify_password('wrong-password',hashed)
