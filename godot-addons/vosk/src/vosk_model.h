#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include "vosk_c_api.hpp"

using namespace godot;

class VoskRecognizer;

// VoskModel owns a native Vosk model loaded from disk. It is a RefCounted
// resource so recognizers can keep it alive for as long as they need it.
class VoskModel : public RefCounted {
	GDCLASS(VoskModel, RefCounted);

private:
	vosk_c::VoskModel *native_model_ = nullptr;
	String loaded_path_;

	static void set_log_level_static(int p_level);

protected:
	static void _bind_methods();

public:
	VoskModel() = default;
	~VoskModel() override;

	// Loads a Vosk model directory. Accepts absolute filesystem paths as well as
	// res:// and user:// paths. Returns false when the model cannot be loaded.
	bool load_model(const String &p_path);
	bool is_loaded() const;
	// Releases the model reference held by this object. Recognizers created from
	// it stay valid because Vosk reference-counts models internally.
	void unload();

	// Free-decoding recognizer (vosk_recognizer_new).
	Ref<VoskRecognizer> create_recognizer(float p_sample_rate);
	// Grammar-constrained recognizer (vosk_recognizer_new_grm). The grammar is a
	// JSON array of phrases, e.g. ["good morning what can i get for you"]. Each
	// phrase is normalized (lowercase, punctuation stripped, spaces collapsed;
	// "[unk]" is preserved) before being passed to Vosk, because the small
	// en-us vocabulary is lowercase and punctuation-free.
	Ref<VoskRecognizer> create_grammar_recognizer(float p_sample_rate, const String &p_grammar_json);
	// Convenience wrapper that serializes candidate sentences and creates the
	// grammar recognizer with the same normalization.
	Ref<VoskRecognizer> create_grammar_recognizer_from_sentences(float p_sample_rate, const PackedStringArray &p_sentences);

	// 0 = default (info/warnings), < 0 = quiet, > 0 = verbose.
	static void set_log_level(int p_level);

	vosk_c::VoskModel *get_native_model() const { return native_model_; }
};
