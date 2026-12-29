abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const signUp = '/login/sign-up';
  static const forgotPassword = '/login/forgot-password';
  static const newPassword = '/new-password';
  static const register = '/register';
  static const guest = '/guest';
  static const accountProblem = '/account';
  static const profile = '/profile';
  static const notifications = '/notifications';
  static const home = '/home';
  static const community = '/community';
  static const courses = '/courses';
  static const messages = '/messages';
  static const workshops = '/workshops';
  static const settings = '/settings';
  static const cart = '/cart';
  static const orders = '/orders';
  static const visionBoards = '/vision-boards';
  static const newVisionBoard = '/vision-boards/new';

  static String visionBoard(String id) => '$visionBoards/$id';
  static String editVisionBoard(String id) => '$visionBoards/$id/edit';
  static String course(String id) => '$courses/$id';
  static String guestCourse(String id) => '$guest/$id';
  static String lesson(String courseId, String lessonId) => '$courses/$courseId/lessons/$lessonId';
  static String purchase(String courseId) => '$courses/$courseId/purchase';
}
