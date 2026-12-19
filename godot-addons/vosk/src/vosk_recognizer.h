#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include "vosk_c_api.hpp"

using namespace godot;

class VoskModel;

// VoskRecognizer wraps either a free-decoding or a grammar-constrained Vosk
// recognizer. Feed 16 kHz mono signed-16-bit little-endian PCM through
// accept_waveform() and read results as raw JSON or parsed Dictionaries.
class VoskRecognizer : public RefCounted {
	GDCLASS(VoskRecognizer, RefCounted);

private:
	vosk_c::VoskRecognizer *native_recognizer_ = nullptr;
	Ref<VoskModel> model_ref_;
	float sample_rate_ = 16000.0f;

	String _to_json(const char *p_json) const;
	Dictionary _to_dictionary(const char *p_json) const;

protected:
	static void _bind_methods();

public:
	VoskRecognizer() = default;
	~VoskRecognizer() override;

	// Internal initializer used by VoskModel; not bound to script.
	void init_native(vosk_c::VoskRecognizer *p_recognizer, const Ref<VoskModel> &p_model, float p_sample_rate);

	bool is_valid() const;
	float get_sample_rate() const;

	// vosk_recognizer_set_words: adds per-word start/end/conf to result().
	void set_words(bool p_enabled);
	// vosk_recognizer_set_partial_words: adds per-word info to partial results.
	void set_partial_words(bool p_enabled);
	void set_max_alternatives(int p_max_alternatives);
	// vosk_recognizer_set_grm: replaces the grammar of an existing recognizer.
	// The JSON array is normalized like create_grammar_recognizer().
	void set_grammar(const String &p_grammar_json);

	// Feeds s16le mono PCM bytes. Returns 1 when an utterance ended (read
	// result()), 0 while decoding continues, -1 on error.
	int accept_waveform(const PackedByteArray &p_pcm_s16le);
	String partial_result_json() const;
	Dictionary partial_result() const;
	String result_json() const;
	Dictionary result() const;
	String final_result_json() const;
	Dictionary final_result() const;
	void reset();
};
