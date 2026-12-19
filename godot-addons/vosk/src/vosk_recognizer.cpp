#include "vosk_recognizer.h"

#include <climits>

#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include "vosk_grammar.hpp"
#include "vosk_model.h"

VoskRecognizer::~VoskRecognizer() {
	if (native_recognizer_ != nullptr) {
		vosk_c::vosk_recognizer_free(native_recognizer_);
		native_recognizer_ = nullptr;
	}
}

void VoskRecognizer::_bind_methods() {
	ClassDB::bind_method(D_METHOD("is_valid"), &VoskRecognizer::is_valid);
	ClassDB::bind_method(D_METHOD("get_sample_rate"), &VoskRecognizer::get_sample_rate);
	ClassDB::bind_method(D_METHOD("set_words", "enabled"), &VoskRecognizer::set_words);
	ClassDB::bind_method(D_METHOD("set_partial_words", "enabled"), &VoskRecognizer::set_partial_words);
	ClassDB::bind_method(D_METHOD("set_max_alternatives", "max_alternatives"), &VoskRecognizer::set_max_alternatives);
	ClassDB::bind_method(D_METHOD("set_grammar", "grammar_json"), &VoskRecognizer::set_grammar);
	ClassDB::bind_method(D_METHOD("accept_waveform", "pcm_s16le"), &VoskRecognizer::accept_waveform);
	ClassDB::bind_method(D_METHOD("partial_result_json"), &VoskRecognizer::partial_result_json);
	ClassDB::bind_method(D_METHOD("partial_result"), &VoskRecognizer::partial_result);
	ClassDB::bind_method(D_METHOD("result_json"), &VoskRecognizer::result_json);
	ClassDB::bind_method(D_METHOD("result"), &VoskRecognizer::result);
	ClassDB::bind_method(D_METHOD("final_result_json"), &VoskRecognizer::final_result_json);
	ClassDB::bind_method(D_METHOD("final_result"), &VoskRecognizer::final_result);
	ClassDB::bind_method(D_METHOD("reset"), &VoskRecognizer::reset);
}

void VoskRecognizer::init_native(vosk_c::VoskRecognizer *p_recognizer, const Ref<VoskModel> &p_model, float p_sample_rate) {
	if (native_recognizer_ != nullptr) {
		vosk_c::vosk_recognizer_free(native_recognizer_);
	}
	native_recognizer_ = p_recognizer;
	model_ref_ = p_model;
	sample_rate_ = p_sample_rate;
}

bool VoskRecognizer::is_valid() const {
	return native_recognizer_ != nullptr;
}

float VoskRecognizer::get_sample_rate() const {
	return sample_rate_;
}

void VoskRecognizer::set_words(bool p_enabled) {
	if (native_recognizer_ == nullptr) {
		return;
	}
	vosk_c::vosk_recognizer_set_words(native_recognizer_, p_enabled ? 1 : 0);
}

void VoskRecognizer::set_partial_words(bool p_enabled) {
	if (native_recognizer_ == nullptr) {
		return;
	}
	vosk_c::vosk_recognizer_set_partial_words(native_recognizer_, p_enabled ? 1 : 0);
}

void VoskRecognizer::set_max_alternatives(int p_max_alternatives) {
	if (native_recognizer_ == nullptr) {
		return;
	}
	vosk_c::vosk_recognizer_set_max_alternatives(native_recognizer_, p_max_alternatives);
}

void VoskRecognizer::set_grammar(const String &p_grammar_json) {
	if (native_recognizer_ == nullptr) {
		return;
	}
	CharString grammar_utf8 = vosk_util::normalize_grammar_json(p_grammar_json).utf8();
	vosk_c::vosk_recognizer_set_grm(native_recognizer_, grammar_utf8.get_data());
}

int VoskRecognizer::accept_waveform(const PackedByteArray &p_pcm_s16le) {
	if (native_recognizer_ == nullptr) {
		UtilityFunctions::push_error("VoskRecognizer.accept_waveform: recognizer is not valid.");
		return -1;
	}
	const int64_t byte_count = p_pcm_s16le.size();
	if (byte_count == 0) {
		return 0;
	}
	if ((byte_count & 1) != 0) {
		UtilityFunctions::push_error("VoskRecognizer.accept_waveform: PCM must be 16-bit s16le (even number of bytes).");
		return -1;
	}
	if (byte_count > INT_MAX) {
		UtilityFunctions::push_error("VoskRecognizer.accept_waveform: chunk is too large.");
		return -1;
	}

	const char *data = reinterpret_cast<const char *>(p_pcm_s16le.ptr());
	return vosk_c::vosk_recognizer_accept_waveform(native_recognizer_, data, static_cast<int>(byte_count));
}

String VoskRecognizer::_to_json(const char *p_json) const {
	if (p_json == nullptr) {
		return String("{}");
	}
	return String::utf8(p_json);
}

Dictionary VoskRecognizer::_to_dictionary(const char *p_json) const {
	Dictionary empty;
	if (p_json == nullptr) {
		return empty;
	}
	Variant parsed = JSON::parse_string(String::utf8(p_json));
	if (parsed.get_type() == Variant::DICTIONARY) {
		return parsed;
	}
	return empty;
}

String VoskRecognizer::partial_result_json() const {
	if (native_recognizer_ == nullptr) {
		return String("{}");
	}
	return _to_json(vosk_c::vosk_recognizer_partial_result(native_recognizer_));
}

Dictionary VoskRecognizer::partial_result() const {
	if (native_recognizer_ == nullptr) {
		return Dictionary();
	}
	return _to_dictionary(vosk_c::vosk_recognizer_partial_result(native_recognizer_));
}

String VoskRecognizer::result_json() const {
	if (native_recognizer_ == nullptr) {
		return String("{}");
	}
	return _to_json(vosk_c::vosk_recognizer_result(native_recognizer_));
}

Dictionary VoskRecognizer::result() const {
	if (native_recognizer_ == nullptr) {
		return Dictionary();
	}
	return _to_dictionary(vosk_c::vosk_recognizer_result(native_recognizer_));
}

String VoskRecognizer::final_result_json() const {
	if (native_recognizer_ == nullptr) {
		return String("{}");
	}
	return _to_json(vosk_c::vosk_recognizer_final_result(native_recognizer_));
}

Dictionary VoskRecognizer::final_result() const {
	if (native_recognizer_ == nullptr) {
		return Dictionary();
	}
	return _to_dictionary(vosk_c::vosk_recognizer_final_result(native_recognizer_));
}

void VoskRecognizer::reset() {
	if (native_recognizer_ == nullptr) {
		return;
	}
	vosk_c::vosk_recognizer_reset(native_recognizer_);
}
