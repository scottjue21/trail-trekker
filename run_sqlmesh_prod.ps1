# Set up environment
Set-Location 'C:\data_pipeline_summer_2025\trail-trekker'

# Run sqlmesh with logging
$log = 'C:\data_pipeline_summer_2025\sqlmesh_run.log'

"$(Get-Date -Format o): Starting sqlmesh run prod" | Add-Content $log
& 'C:\data_pipeline_summer_2025\.venv\Scripts\sqlmesh.exe' run prod 2>&1 | Add-Content $log
"$(Get-Date -Format o): Completed sqlmesh run prod" | Add-Content $log