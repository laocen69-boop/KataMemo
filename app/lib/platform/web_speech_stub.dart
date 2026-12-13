library;

bool get isWebSpeechSupported => false;

Future<({String? text, String? error})> recognizeIndonesianWebSpeech() async =>
    (text: null, error: '当前平台不支持浏览器内置语音识别');
