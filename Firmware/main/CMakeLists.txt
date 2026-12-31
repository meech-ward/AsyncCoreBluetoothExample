idf_component_register(SRCS "main.cpp" "board.cpp"
    PRIV_REQUIRES bt nvs_flash esp_timer esp_driver_gpio esp_app_format esp_hw_support)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
