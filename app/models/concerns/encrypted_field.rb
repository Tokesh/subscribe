# frozen_string_literal: true

# Stores a field encrypted with AES-256-GCM under a key derived from SECRET_KEY_BASE, one key per field.
# Mongoid has no `encrypts`, and client-side field encryption would need libmongocrypt and a key vault.
#
#   encrypted_field :password # password, password=, password_ciphertext, password_unreadable?
#
# The getter returns nil when the value can't be decrypted, for example after SECRET_KEY_BASE changed,
# so the owner can enter it again rather than meet an error.
module EncryptedField
  extend ActiveSupport::Concern

  class_methods do
    def encrypted_field(name)
      ciphertext = :"#{name}_ciphertext"
      field ciphertext, type: String

      define_method(name) { self.class.decrypt_field(name, self[ciphertext]) }
      define_method(:"#{name}=") { |value| self[ciphertext] = self.class.encrypt_field(name, value) }
      define_method(:"#{name}_unreadable?") { self[ciphertext].present? && public_send(name).nil? }
    end

    def encrypt_field(name, value)
      field_encryptor(name).encrypt_and_sign(value.to_s) unless value.nil?
    end

    def decrypt_field(name, ciphertext)
      field_encryptor(name).decrypt_and_verify(ciphertext) if ciphertext
    rescue ActiveSupport::MessageEncryptor::InvalidMessage
      nil
    end

    def field_encryptor(name)
      key = Rails.application.key_generator.generate_key("encrypted_field/#{model_name.singular}/#{name}", 32)
      ActiveSupport::MessageEncryptor.new(key, cipher: 'aes-256-gcm')
    end
  end
end
