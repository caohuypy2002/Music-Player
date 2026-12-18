cmake_minimum_required(VERSION 3.16)

project(ASSIGMENT_MusicPlayer VERSION 0.1 LANGUAGES CXX)

set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Quick Multimedia QuickControls2 Widgets ShaderTools Svg)

qt_add_executable(appASSIGMENT_MusicPlayer
    main.cpp
    Resource.qrc
)

qt_add_qml_module(appASSIGMENT_MusicPlayer
    URI ASSIGMENT_MusicPlayer
    VERSION 1.0
    QML_FILES
        Main.qml
        AppIcon.qml
        FrostedSurface.qml
        CrossfadeArt.qml
        AmbientBackdrop.qml
        HeroDeckStage.qml
        CassetteDeckView.qml
        StudioHudBar.qml
        ControlConsolePanel.qml
        CustomButton.qml
        ProgressBar.qml
        VolumeBar.qml
        PlaylistView.qml
        EqualizerView.qml
        MoreMenu.qml
        SongInfoPanel.qml
        KeyboardFunction.qml
        LiveLyricsStage.qml
        PlaylistPanel.qml
        EqualizerPanel.qml
        SpectrumVisualizer.qml
        VuMeterVisualizer.qml
        StylusMicroCamView.qml
        MiniDockWindow.qml
        DesktopLyricBar.qml
        CommandPalette.qml
        WeatherParticlesOverlay.qml
        CoverGalleryStage.qml
        CinemaStageOverlay.qml
        DynamicIslandToast.qml
        LyricShareModal.qml
        QuickTourOverlay.qml
        MarqueeText.qml
        PlayingBarsIcon.qml
        PhosphorScopeVisualizer.qml
        SonicGalaxyStage.qml
    SOURCES
        musicloader.h
        musicloader.cpp
        customimage.h
        customimage.cpp
        gpuscopeitem.h
        gpuscopeitem.cpp
        audiodspengine.h
        audiodspengine.cpp
        traycontroller.h
        traycontroller.cpp
        waveformworker.h
        waveformworker.cpp
)

# Qt for iOS sets MACOSX_BUNDLE_GUI_IDENTIFIER automatically since Qt 6.1.
# If you are developing for iOS or macOS you should consider setting an
# explicit, fixed bundle identifier manually though.
set_target_properties(appASSIGMENT_MusicPlayer PROPERTIES
#    MACOSX_BUNDLE_GUI_IDENTIFIER com.example.appASSIGMENT_MusicPlayer
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

target_link_libraries(appASSIGMENT_MusicPlayer
    PRIVATE Qt6::Core Qt6::Quick Qt6::Multimedia Qt6::QuickControls2 Qt6::Widgets Qt6::ShaderTools Qt6::Svg
)
if (WIN32)
    target_link_libraries(appASSIGMENT_MusicPlayer PRIVATE user32)
endif()

if (CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(appASSIGMENT_MusicPlayer PRIVATE $<$<CONFIG:Debug>:-Og> $<$<NOT:$<CONFIG:Debug>>:-O2> -fno-math-errno)
elseif (MSVC)
    target_compile_options(appASSIGMENT_MusicPlayer PRIVATE $<$<NOT:$<CONFIG:Debug>>:/O2>)
endif()

qt_add_shaders(appASSIGMENT_MusicPlayer "app_shaders"
    BASE "shaders"
    PREFIX "/shaders"
    FILES
        shaders/ambient_mesh.frag
        shaders/living_backdrop.frag
        shaders/ferrofluid_stage.frag
)

include(GNUInstallDirs)
install(TARGETS appASSIGMENT_MusicPlayer
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
