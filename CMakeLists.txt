cmake_minimum_required(VERSION 3.16)

project(flex_player VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

find_package(Qt6 REQUIRED COMPONENTS Quick Network OpenGL Gui DBus)
find_package(PkgConfig REQUIRED)
pkg_check_modules(MPV REQUIRED mpv)
add_subdirectory(3rdparty/mpvqt)

include(CTest)

qt_standard_project_setup()
if(COMMAND qt_policy)
    qt_policy(SET QTP0001 NEW)
    qt_policy(SET QTP0004 NEW)
endif()

set(APP_QML_FILES
    src/Main.qml src/MainContentStack.qml src/TopToolbar.qml src/AppConfig.qml src/GlobalController.qml src/SettingsWindow.qml src/PlayerView.qml src/SidebarView.qml src/LibraryRail.qml src/ContinueWatchingRail.qml src/PosterRailList.qml src/SearchPopup.qml src/SearchResultsView.qml src/MoviePosterDelegate.qml src/ArtistDetailsView.qml src/AlbumDetailsView.qml src/PlaylistDetailsView.qml src/DetailsTopBar.qml src/DetailsBackButton.qml src/DetailsHeaderRow.qml src/StarRatingControl.qml src/PlaylistQueueView.qml src/PlaylistQueueShortcuts.qml src/PosterScrollController.qml src/FlexWheelHandler.qml src/FlexScrollBar.qml src/CopyableText.qml src/CopyIconButton.qml src/CopyableHeading.qml src/ToastOverlay.qml src/PosterMutationTracker.qml
    src/MovieDetailsView.qml src/MatchMovieDialog.qml src/DetailsCastList.qml src/StyleTagsRow.qml src/SeriesDetailsView.qml src/SeasonDetailsView.qml src/LibraryRecommendView.qml src/LibrarySectionHeader.qml src/LibraryBrowserView.qml src/FixedFilterChip.qml src/ValueFilterChip.qml
    src/AdvancedFilterChip.qml src/CollectionMoviesView.qml src/HomeView.qml src/ServerOfflineOverlay.qml src/MusicBrowserView.qml src/MusicBrowserMenus.qml src/MusicLibrarySidebarPanel.qml src/FlexComboBox.qml src/FlexButton.qml src/FlexCheckBox.qml src/FlexMenu.qml src/FlexMenuItem.qml src/DialogTextInput.qml src/SavePlaylistDialog.qml src/SaveSmartCollectionDialog.qml src/TrackDetailsDialog.qml src/SettingsLoginTab.qml src/SettingsLibrariesTab.qml src/SettingsHotkeysTab.qml src/SettingsPlaybackTab.qml src/SettingsAppearanceTab.qml src/PlayerControlBar.qml src/MusicTransportBar.qml src/MediaProgressSlider.qml src/PlaylistColumnHeader.qml src/PlaylistTrackRow.qml src/MusicRecommendedTab.qml src/AuthErrorBanner.qml src/SseRefreshCoordinator.qml src/AddToCollectionDialog.qml src/Theme.js src/AppTabs.js src/LibraryIcons.js src/FilterFieldCatalog.js src/LibraryFilterHelper.js src/PlaylistQueueHelper.js src/PlaylistApiHelper.js src/MusicFolderTreeHelper.js src/PlexUrlHelper.js src/PlexDetailsHelper.js
)

set(APP_RESOURCES
    assets/imdb_logo.svg assets/flex_icon.svg assets/repeat.svg assets/repeat_on.svg assets/repeat_one.svg assets/folder.svg assets/list-ul.svg assets/play.svg assets/pause.svg assets/subtitles.svg
)

qt_add_library(flex_plex STATIC)
qt_add_qml_module(flex_plex
    URI flex.plex
    VERSION 1.0
    OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/flex/plex
    SOURCES
        src/PlexJson.cpp src/PlexJson.h
        src/PlexNetwork.cpp src/PlexNetwork.h
        src/PlexApiClient.cpp src/PlexApiClient.h
        src/SystemIntegration.cpp src/SystemIntegration.h
        src/PlexModel.cpp src/PlexModel.h
        src/PlexAuth.cpp src/PlexAuth.h
        src/PlexConnectionManager.cpp src/PlexConnectionManager.h
        src/PlexNotificationListener.cpp src/PlexNotificationListener.h
        src/ScreenSaverInhibitor.cpp src/ScreenSaverInhibitor.h
)
target_include_directories(flex_plex PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(flex_plex PUBLIC Qt6::Quick Qt6::Network Qt6::DBus)

qt_add_library(flex_mpv STATIC)
qt_add_qml_module(flex_mpv
    URI flex.mpv
    VERSION 1.0
    OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/flex/mpv
    SOURCES
        src/MpvItem.cpp src/MpvItem.h
)
target_include_directories(flex_mpv PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${MPV_INCLUDE_DIRS})
target_link_libraries(flex_mpv PUBLIC Qt6::Quick Qt6::OpenGL MpvQt::MpvQt ${MPV_LIBRARIES})

# Main Application
qt_add_executable(flex_player_app src/main.cpp)

qt_add_qml_module(flex_player_app
    URI flex_player
    VERSION 1.0
    QML_FILES ${APP_QML_FILES}
    RESOURCES ${APP_RESOURCES}
)

target_link_libraries(flex_player_app PRIVATE flex_plex flex_plexplugin flex_mpv flex_mpvplugin Qt6::Quick Qt6::Network Qt6::OpenGL Qt6::DBus MpvQt::MpvQt ${MPV_LIBRARIES})

# Test Executables
if(BUILD_TESTING)
    find_package(Qt6 REQUIRED COMPONENTS Test QuickTest)
    qt_add_executable(flex_player_test tests/main_test.cpp)

    qt_add_qml_module(flex_player_test
        URI flex_player_test_module
        VERSION 1.0
        QML_FILES ${APP_QML_FILES}
        RESOURCES ${APP_RESOURCES}
    )

    target_link_libraries(flex_player_test PRIVATE flex_plex flex_plexplugin flex_mpv flex_mpvplugin Qt6::Quick Qt6::Network Qt6::OpenGL Qt6::DBus Qt6::Test Qt6::QuickTest MpvQt::MpvQt ${MPV_LIBRARIES})
    target_compile_definitions(flex_player_test PRIVATE QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests")
    add_test(NAME flex_player_test COMMAND flex_player_test)

    qt_add_executable(flex_player_cpp_test tests/cpp/tst_plex_cpp.cpp)
    target_link_libraries(flex_player_cpp_test PRIVATE flex_plex Qt6::Test)
    add_test(NAME flex_player_cpp_test COMMAND flex_player_cpp_test)
    set_tests_properties(flex_player_cpp_test PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;FLEX_PLAYER_TEST_MODE=1")
endif()

option(BUILD_PHYS_PROBES "Build physical GPU/VAAPI/Wayland hardware probes in tests/phys" OFF)
if(BUILD_PHYS_PROBES)
    add_subdirectory(tests/phys)
endif()


# Install App
install(TARGETS flex_player_app
    RUNTIME DESTINATION bin
)

# Install Desktop file
install(FILES io.github.danilovsergei.flex-player.desktop
    DESTINATION share/applications
)

# Install Icon
install(FILES assets/flex_icon.svg
    DESTINATION share/icons/hicolor/scalable/apps
    RENAME io.github.danilovsergei.flex-player.svg
)

# Install Metainfo
install(FILES io.github.danilovsergei.flex-player.metainfo.xml
    DESTINATION share/metainfo
)
 
