class ModerationConfig {
  const ModerationConfig._();

  static const bool useDummy = bool.fromEnvironment(
    'MODERATION_USE_DUMMY',
    defaultValue: false,
  );
}
