mod api;
mod control;
mod service;

use std::sync::Arc;
use tauri::Manager;

fn main() {
    tauri::Builder::default()
        .manage(service::ServiceState::new())
        .setup(|app| {
            let state = app.state::<service::ServiceState>();
            let st = Arc::clone(&state.0);
            service::restore_config(&st);
            service::spawn_ticker(app.handle().clone(), Arc::clone(&st));
            control::spawn(app.handle().clone(), st);
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            service::service_status,
            service::service_start,
            service::service_stop,
            service::service_set_port,
            service::service_set_root,
            service::service_pick_root,
            service::service_reveal_root,
            service::service_open_panel,
            service::service_lan,
            service::service_logs_tail,
            service::service_logs_clear,
            api::api_get,
            api::copy_text,
            control::control_info,
            control::control_tail,
        ])
        .build(tauri::generate_context!())
        .expect("error while building tauri application")
        .run(|app_handle, event| match event {
            tauri::RunEvent::ExitRequested { .. } => {
                service::shutdown(app_handle);
                control::cleanup();
            }
            tauri::RunEvent::Exit => {
                service::shutdown(app_handle);
                control::cleanup();
            }
            _ => {}
        });
}
