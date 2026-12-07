class CustomTrainingExercise {
  final String id;
  final String name;
  final bool archived;
  final List<String> previousNames;

  const CustomTrainingExercise({
    required this.id,
    required this.name,
    this.archived = false,
    this.previousNames = const [],
  });
}
