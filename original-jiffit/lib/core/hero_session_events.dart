import 'dart:async';

sealed class HeroSessionEvent {
  const HeroSessionEvent();
}

class HeroSessionRefreshed extends HeroSessionEvent {
  final String accessToken;
  final Map<String, dynamic> hero;
  final Map<String, dynamic> outcome;

  const HeroSessionRefreshed(this.accessToken, this.hero, this.outcome);
}

class HeroSessionCleared extends HeroSessionEvent {
  const HeroSessionCleared();
}

final heroSessionEvents = StreamController<HeroSessionEvent>.broadcast();
