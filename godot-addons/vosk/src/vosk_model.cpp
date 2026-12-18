#include "vosk_model.h"

#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/classes/project_settings.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include "vosk_grammar.hpp"
#include "vosk_recognizer.h"

VoskModel::~VoskModel() {
	unload();
}

void VoskModel::_bind_methods() {
	ClassDB::bind_method(D_METHOD("load_model", "path"), &VoskModel::load_model);
	ClassDB::bind_method(D_METHOD("is_loaded"), &VoskModel::is_loaded);
	ClassDB::bind_method(D_METHOD("unload"), &VoskModel::unload);
	ClassDB::bind_method(D_METHOD("create_recognizer", "sample_rate"), &VoskModel::create_recognizer);
	ClassDB::bind_method(D_METHOD("create_grammar_recognizer", "sample_rate", "grammar_json"), &VoskModel::create_grammar_recognizer);
	ClassDB::bind_method(D_METHOD("create_grammar_recognizer_from_sentences", "sample_rate", "sentences"), &VoskModel::create_grammar_recognizer_from_sentences);
	ClassDB::bind_static_method("VoskModel", D_METHOD("set_log_level", "level"), &VoskModel::set_log_level_static);
}

bool VoskModel::load_model(const String &p_path) {
	if (p_path.is_empty()) {
		UtilityFunctions::push_error("VoskModel.load_model: model path is empty.");
		return false;
	}

	String resolved = p_path;
	if (resolved.begins_with("res://") || resolved.begins_with("user://")) {
		resolved = ProjectSettings::get_singleton()->globalize_path(resolved);
	}

	if (native_model_ != nullptr) {
		unload();
	}

	CharString path_utf8 = resolved.utf8();
	native_model_ = vosk_c::vosk_model_new(path_utf8.get_data());
	if (native_model_ == nullptr) {
		UtilityFunctions::push_error(String("VoskModel.load_model: failed to load Vosk model from '") + resolved + "'.");
		return false;
	}

	loaded_path_ = resolved;
	return true;
}

bool VoskModel::is_loaded() const {
	return native_model_ != nullptr;
}

void VoskModel::unload() {
	if (native_model_ != nullptr) {
		vosk_c::vosk_model_free(native_model_);
		native_model_ = nullptr;
	}
	loaded_path_ = String();
}

Ref<VoskRecognizer> VoskModel::create_recognizer(float p_sample_rate) {
	Ref<VoskRecognizer> result;
	if (native_model_ == nullptr) {
		UtilityFunctions::push_error("VoskModel.create_recognizer: model is not loaded.");
		return result;
	}
	if (p_sample_rate <= 0.0f) {
		UtilityFunctions::push_error("VoskModel.create_recognizer: sample_rate must be positive.");
		return result;
	}

	vosk_c::VoskRecognizer *native = vosk_c::vosk_recognizer_new(native_model_, p_sample_rate);
	if (native == nullptr) {
		UtilityFunctions::push_error("VoskModel.create_recognizer: vosk_recognizer_new failed.");
		return result;
	}

	result.instantiate();
	result->init_native(native, Ref<VoskModel>(this), p_sample_rate);
	return result;
}

Ref<VoskRecognizer> VoskModel::create_grammar_recognizer(float p_sample_rate, const String &p_grammar_json) {
	Ref<VoskRecognizer> result;
	if (native_model_ == nullptr) {
		UtilityFunctions::push_error("VoskModel.create_grammar_recognizer: model is not loaded.");
		return result;
	}
	if (p_sample_rate <= 0.0f) {
		UtilityFunctions::push_error("VoskModel.create_grammar_recognizer: sample_rate must be positive.");
		return result;
	}
	if (p_grammar_json.strip_edges().is_empty()) {
		UtilityFunctions::push_error("VoskModel.create_grammar_recognizer: grammar_json is empty.");
		return result;
	}

	CharString grammar_utf8 = vosk_util::normalize_grammar_json(p_grammar_json).utf8();
	vosk_c::VoskRecognizer *native = vosk_c::vosk_recognizer_new_grm(native_model_, p_sample_rate, grammar_utf8.get_data());
	if (native == nullptr) {
		UtilityFunctions::push_error("VoskModel.create_grammar_recognizer: vosk_recognizer_new_grm failed (grammar must be a JSON array of phrases).");
		return result;
	}

	result.instantiate();
	result->init_native(native, Ref<VoskModel>(this), p_sample_rate);
	return result;
}

Ref<VoskRecognizer> VoskModel::create_grammar_recognizer_from_sentences(float p_sample_rate, const PackedStringArray &p_sentences) {
	Array grammar_array;
	for (int64_t i = 0; i < p_sentences.size(); i++) {
		grammar_array.push_back(p_sentences[i]);
	}
	// JSON array of strings, passed verbatim to vosk_recognizer_new_grm().
	String grammar_json = JSON::stringify(grammar_array);
	return create_grammar_recognizer(p_sample_rate, grammar_json);
}

void VoskModel::set_log_level_static(int p_level) {
	vosk_c::vosk_set_log_level(p_level);
}
